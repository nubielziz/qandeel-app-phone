import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:imei_hub/core/environment.dart';

/// An account on the local backend.
typedef TestAccount = ({int id, String email, String password, bool isMerchant});

/// The backend on this machine with its demo data, its mail server, and what only staff can do.
///
/// Staff steps go through the shop's own test helpers (`e2e/admin.ts`, run by Bun), so this public repository says nothing about
/// the staff API and holds no sign-in of it. `SHOP_E2E` names the folder of those helpers; without it the integration tests are
/// skipped.
final class LocalBackend {
  LocalBackend._(this._helpers, this.environment);

  static final String? _folder = Platform.environment['SHOP_E2E'];

  /// Why the tests of a group do not run, or false when they do (the `skip` argument of `group`).
  static final Object skip = _folder == null
      ? 'needs a local backend: see "Integration tests" in docs/ARCHITECTURE.md'
      : false;

  /// Never anything but this machine: these tests write.
  static final LocalBackend instance = () {
    final environment = environmentWith();
    if (!const {'localhost', '127.0.0.1'}.contains(environment.apiBaseUrl.host)) {
      throw StateError('The integration tests run only against this machine, not ${environment.apiBaseUrl}');
    }
    return LocalBackend._(_folder!, environment);
  }();

  /// The settings of the development build, with some of them changed.
  static AppEnvironment environmentWith([Map<String, String> changed = const {}]) {
    final json = jsonDecode(File('config/development.json').readAsStringSync()) as Map<String, dynamic>;
    return AppEnvironment.fromValues({...json.cast<String, String>(), ...changed});
  }

  final String _helpers;
  final AppEnvironment environment;

  /// The token the anti-bot check of a development backend accepts.
  static const humanToken = 'XXXX.DUMMY.TOKEN.XXXX';

  static const _newPassword = 'Integration-Test-4821';

  final Dio _mail = Dio(BaseOptions(baseUrl: 'http://localhost:8025'));
  final Set<String> _usedLinks = {};

  /// An address nobody owns: its mail stays on this machine.
  static String freshEmail([String prefix = 'app']) {
    final random = Random();
    final tail = [for (var i = 0; i < 10; i++) random.nextInt(36).toRadixString(36)].join();
    return '$prefix-$tail@example.test';
  }

  /// A network address of its own: the API counts its limits per address, and all tests share this machine's one.
  static String freshAddress() => [10, for (var i = 0; i < 3; i++) 1 + Random().nextInt(253)].join('.');

  /// Calls one function of the shop's staff helpers and gives what it answers.
  Future<Object?> staff(String function, List<Object?> arguments) async {
    final script =
        'import * as admin from ${jsonEncode('$_helpers/admin.ts')};'
        'const answer = await admin[process.argv[1]](...JSON.parse(process.argv[2]));'
        'process.stdout.write("\\n" + JSON.stringify(answer ?? null));';
    final result = await Process.run('bun', ['-e', script, function, jsonEncode(arguments)]);
    if (result.exitCode != 0) throw StateError('Staff step $function failed: ${result.stderr}');
    return jsonDecode(LineSplitter.split(result.stdout as String).last);
  }

  /// A new account with a password and a proven address. A retail account can also be made by the app itself; a merchant rank is
  /// something only staff give.
  Future<TestAccount> newAccount({bool isMerchant = false}) async {
    final email = freshEmail(isMerchant ? 'merchant' : 'retail');
    final id = await staff('createAccount', [
      {'email': email, 'rank': isMerchant ? 'merchant' : 'retail'},
    ]);
    final link = await mailedLink(email, path: '/set-password');
    final headers = {'Origin': environment.shopOrigin, 'x-forwarded-for': freshAddress()};
    final answer = await Dio(BaseOptions(headers: headers)).postUri<void>(
      environment.apiBaseUrl.resolve('/client/auth/password/reset'),
      data: {'token': Uri.parse(link).queryParameters['token'], 'password': _newPassword},
    );
    if (answer.statusCode != 204) throw StateError('No password was set: ${answer.statusCode}');
    return (id: id! as int, email: email, password: _newPassword, isMerchant: isMerchant);
  }

  /// Adds [amount] dollars to the wallet of [account], whichever kind its rank has.
  Future<void> credit(TestAccount account, String amount) async {
    if (!account.isMerchant) await staff('ensureStoreWallet', []);
    await staff('creditAccount', [account.id, amount]);
  }

  /// Waits for a mail to [email] with a link to a page of the shop, whose whole path matches [path]. Each link is given once.
  Future<String> mailedLink(String email, {required Pattern path}) async {
    final shopLink = RegExp('${RegExp.escape(environment.shopOrigin)}/[^\\s"\'<>)\\]]+');
    for (var i = 0; i < 100; i++) {
      final found = await _mail.get<Map<String, dynamic>>(
        '/api/v1/search',
        queryParameters: {'query': 'to:"$email"', 'limit': 10},
      );
      for (final message in (found.data!['messages'] as List<dynamic>).cast<Map<String, dynamic>>()) {
        final mail = await _mail.get<Map<String, dynamic>>('/api/v1/message/${message['ID']}');
        final text = '${mail.data!['Text']}\n${mail.data!['HTML']}'.replaceAll('&amp;', '&');
        for (final match in shopLink.allMatches(text)) {
          final link = match[0]!;
          final linked = Uri.parse(link).path;
          if (path.matchAsPrefix(linked)?.end == linked.length && _usedLinks.add(link)) return link;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    throw TimeoutException('No mail to $email with a link to $path');
  }
}

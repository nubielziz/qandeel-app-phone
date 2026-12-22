import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show AppLifecycleState;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/bootstrap.dart';
import 'package:imei_hub/core/antibot/turnstile_check.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/environment.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/network/session_cookies.dart';
import 'package:imei_hub/core/storage/json_store.dart';
import 'package:imei_hub/core/storage/secure_store.dart';
import 'package:imei_hub/features/checkout/application/checkout_providers.dart';
import 'package:imei_hub/features/checkout/domain/unfinished_checkout.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';

import '../../support/contract.dart';

const _pathChannel = MethodChannel('plugins.flutter.io/path_provider');

/// The secure storage of a device whose keystore fails for some operations.
final class _BrokenKeystore extends MapBase<String, String> {
  _BrokenKeystore({this.reads = false, this.wipes = false});

  final bool reads;
  final bool wipes;
  final Map<String, String> _values = {};

  static Never _fail() => throw PlatformException(code: 'keystore', message: 'The keystore cannot be used');

  @override
  String? operator [](Object? key) => reads ? _fail() : _values[key];

  @override
  void operator []=(String key, String value) => _values[key] = value;

  @override
  void clear() => wipes ? _fail() : _values.clear();

  @override
  Iterable<String> get keys => _values.keys;

  @override
  String? remove(Object? key) => _values.remove(key);
}

AppEnvironment _environment({String api = 'https://api.example', String flavor = 'development'}) =>
    AppEnvironment.fromValues({
      'APP_ENV': flavor,
      'API_BASE_URL': api,
      'SHOP_ORIGIN': 'https://shop.example',
      'TURNSTILE_SITE_KEY': 'site-key',
    });

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  // The binding answers every request with 400 by itself; one test here talks to a server on the loopback.
  HttpOverrides.global = null;

  late Directory support;
  late Map<String, String> secrets;
  var pathCalls = 0;

  setUp(() {
    support = Directory.systemTemp.createTempSync('bootstrap');
    pathCalls = 0;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(_pathChannel, (call) async {
      expect(call.method, 'getApplicationSupportDirectory');
      pathCalls++;
      return support.path;
    });
    secrets = {};
    FlutterSecureStorage.setMockInitialValues(secrets);
  });

  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(_pathChannel, null);
    support.deleteSync(recursive: true);
  });

  /// Marks the app as started before, so that the start keeps what is in the secure store.
  void installed() => File('${support.path}/installed').createSync();

  Future<SessionState> restored(ProviderContainer container, {Duration limit = const Duration(seconds: 5)}) async {
    final done = Completer<SessionState>();
    final subscription = container.listen(sessionControllerProvider, (_, state) {
      if (state is! SessionRestoring && !done.isCompleted) done.complete(state);
    }, fireImmediately: true);
    try {
      return await done.future.timeout(limit, onTimeout: () => container.read(sessionControllerProvider));
    } finally {
      subscription.close();
    }
  }

  Future<ProviderContainer> started({AppEnvironment? environment}) async {
    final container = await bootstrap(environment: environment ?? _environment());
    addTearDown(container.dispose);
    return container;
  }

  String everythingOnDisk() => [
    for (final file in support.listSync(recursive: true).whereType<File>()) '${file.path}\n${file.readAsStringSync()}',
  ].join('\n');

  // First in the file: the lifecycle listener of a start lives as long as the process, also after its container is gone.
  test('the app counts as away only when it is hidden', () async {
    final container = await bootstrap(environment: _environment());
    await restored(container);
    bool active() => container.read(appActiveProvider);

    for (final (state, expected) in [
      (AppLifecycleState.resumed, true),
      (AppLifecycleState.inactive, true),
      (AppLifecycleState.hidden, false),
      (AppLifecycleState.paused, false),
      (AppLifecycleState.hidden, false),
      (AppLifecycleState.inactive, true),
      (AppLifecycleState.resumed, true),
    ]) {
      binding.handleAppLifecycleStateChanged(state);
      expect(active(), expected, reason: state.name);
    }
  });

  test('a build without settings stops with the name of what is missing, before anything is touched', () async {
    secrets['kept'] = 'secret';

    await expectLater(
      bootstrap(),
      throwsA(isA<StateError>().having((e) => e.message, 'message', contains('APP_ENV is missing'))),
    );

    expect(pathCalls, 0);
    expect(secrets, {'kept': 'secret'});
    expect(support.listSync(), isEmpty);
  });

  test('the given settings are the ones read, and only a development build logs requests', () async {
    final development = _environment();
    final first = await started(environment: development);
    await restored(first);
    expect(first.read(environmentProvider), same(development));
    expect(first.read(sessionCookiesProvider).apiBase, development.apiBaseUrl);
    expect(first.read(requestLogProvider), isNotNull);

    final production = await started(environment: _environment(flavor: 'production'));
    await restored(production);
    expect(production.read(requestLogProvider), isNull);
  });

  test('every provider that has no value of its own gets one', () async {
    final container = await started();
    await restored(container);
    final readers = <String, Object? Function()>{
      'environmentProvider': () => container.read(environmentProvider),
      'jsonStoreProvider': () => container.read(jsonStoreProvider),
      'humanCheckProvider': () => container.read(humanCheckProvider),
    };
    // Found in the sources, so a new provider of this kind makes this test fail until it is read above.
    final declaration = RegExp(r'final (\w+Provider)\b[^;]*?(?:_missing\(|throw (?:StateError|UnimplementedError))');
    final withoutValue = {
      for (final file in Directory('lib').listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart'))
          for (final match in declaration.allMatches(file.readAsStringSync())) match.group(1)!,
    };

    expect(withoutValue, readers.keys.toSet());
    for (final MapEntry(:key, :value) in readers.entries) {
      expect(value, returnsNormally, reason: key);
    }
    expect(container.read(humanCheckProvider), isA<TurnstileCheck>());
    expect(container.read(secureStoreProvider), isA<DeviceSecureStore>());
    expect((container.read(jsonStoreProvider) as FileJsonStore).directory.path, '${support.path}/public');
  });

  test('a secret goes to the secure store and a public choice to disk, never the other way round', () async {
    final container = await started();
    await restored(container);

    await container.read(guestOrdersProvider).remember('guest-token-9', label: 'A-1');
    await container.read(shopRepositoryProvider).saveChosenCurrency('EGP');

    expect(secrets['guest.orders'], contains('guest-token-9'));
    expect(secrets.values.join(), isNot(contains('EGP')));
    expect(everythingOnDisk(), isNot(contains('guest-token-9')));
    final onDisk = support
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.readAsStringSync().contains('EGP'));
    expect(onDisk.single.parent.path, '${support.path}/public');
  });

  test('a new install forgets what the old one left, and the next start keeps what is its own', () async {
    secrets['guest.orders'] = 'left by the old install';

    final first = await started();
    await restored(first);
    expect(secrets, isEmpty);

    await first.read(guestOrdersProvider).remember('new-token', label: 'A-2');
    final second = await started();
    await restored(second);
    expect(secrets['guest.orders'], contains('new-token'));
  });

  test('a stored session is restored by the start itself, with its live stream, and leaves nothing on disk', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final account = contractRoute('GET', '/store/v1/me').example! as Map<String, dynamic>;
    final me = Completer<HttpHeaders>();
    final stream = Completer<HttpHeaders>();
    server.listen((request) async {
      final response = request.response;
      if (request.uri.path == '/store/v1/me') {
        me.complete(request.headers);
        response.headers.contentType = ContentType.json;
        response.write(jsonEncode(account));
        await response.close();
      } else if (request.uri.path == '/store/v1/me/stream' && !stream.isCompleted) {
        stream.complete(request.headers);
        response.bufferOutput = false;
        response.headers.contentType = ContentType('text', 'event-stream');
        response.write('event: ready\ndata: {"resumed":false}\n\n');
        await response.flush();
      } else {
        response.statusCode = HttpStatus.notFound;
        await response.close();
      }
    });
    final api = 'http://127.0.0.1:${server.port}';
    installed();
    // What a sign-in of an earlier run left in the secure store.
    await SessionCookies(store: const DeviceSecureStore(), apiBase: Uri.parse(api)).jar.saveFromResponse(
      Uri.parse(api),
      [Cookie('session', 'session-secret-7')..path = '/', Cookie('csrf_token_store', 'csrf-secret-7')..path = '/'],
    );

    final container = await started(environment: _environment(api: api));
    // Nothing but the start asks for the session.
    final headers = await me.future.timeout(const Duration(seconds: 5));
    final state = await restored(container);

    expect(headers.value('origin'), 'https://shop.example');
    expect(headers.value('cookie'), contains('session-secret-7'));
    expect(state, isA<SignedIn>());
    final live = await stream.future.timeout(const Duration(seconds: 5));
    expect(live.value('cookie'), contains('session-secret-7'));
    final disk = everythingOnDisk();
    for (final private in ['session-secret-7', 'csrf-secret-7', account['email']! as String]) {
      expect(disk, isNot(contains(private)));
    }
  });

  test('the unfinished checkout of an account leaves the device with the sign-out, with no screen open', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final account = contractRoute('GET', '/store/v1/me').example! as Map<String, dynamic>;
    server.listen((request) async {
      final response = request.response;
      switch (request.uri.path) {
        case '/store/v1/me':
          response.headers.contentType = ContentType.json;
          response.write(jsonEncode(account));
        case '/client/auth/logout':
          response.statusCode = HttpStatus.noContent;
        default:
          response.statusCode = HttpStatus.notFound;
      }
      await response.close();
    });
    final api = 'http://127.0.0.1:${server.port}';
    installed();
    await SessionCookies(store: const DeviceSecureStore(), apiBase: Uri.parse(api)).jar.saveFromResponse(
      Uri.parse(api),
      [Cookie('session', 'session-secret-7')..path = '/', Cookie('csrf_token_store', 'csrf-secret-7')..path = '/'],
    );
    final container = await started(environment: _environment(api: api));
    expect(await restored(container), isA<SignedIn>());

    await container
        .read(unfinishedCheckoutStoreProvider)
        .keep(
          UnfinishedCheckout(token: 'checkout-token-7', slug: 'service', quantity: 1, ownerId: account['id'] as int?),
        );
    expect(secrets.values.join(), contains('checkout-token-7'));
    await container.read(sessionControllerProvider.notifier).signOut();
    await pumpEventQueue();
    expect(container.read(sessionControllerProvider), isA<SignedOut>());
    expect(secrets.values.join(), isNot(contains('checkout-token-7')));
  });

  test('public copies that cannot be read or written do not stop the start', () async {
    installed();
    final public = Directory('${support.path}/public')..createSync();
    File('${public.path}/damaged.json').writeAsBytesSync([0xff, 0xfe, 0x00]);
    File('${public.path}/half.json').writeAsStringSync('{"data":');

    final first = await started();
    expect(await restored(first), isA<SignedOut>());
    expect(await first.read(jsonStoreProvider).read('damaged'), isNull);
    expect(await first.read(jsonStoreProvider).read('half'), isNull);

    // A file stands where the folder belongs.
    public.deleteSync(recursive: true);
    File(public.path).createSync();
    final second = await started();
    expect(await restored(second), isA<SignedOut>());
    await second.read(jsonStoreProvider).write('key', 'value');
    expect(await second.read(jsonStoreProvider).read('key'), isNull);
  });

  /// Starts the app and waits for the session; what nobody catches on the way is collected instead of ending the test.
  Future<({SessionState? state, Object? startError, List<Object> uncaught})> startOnBrokenDevice() async {
    final done = Completer<({SessionState? state, Object? startError})>();
    final uncaught = <Object>[];
    final guarded = runZonedGuarded(() async {
      try {
        final container = await started();
        done.complete((state: await restored(container, limit: const Duration(seconds: 2)), startError: null));
      } on Object catch (error) {
        done.complete((state: null, startError: error));
      }
    }, (error, _) => uncaught.add(error));
    unawaited(guarded);
    final (:state, :startError) = await done.future;
    return (state: state, startError: startError, uncaught: uncaught);
  }

  test('a keystore that cannot be read at the start is told, and nothing in it is lost', () async {
    installed();
    final keystore = _BrokenKeystore(reads: true)..['guest.orders'] = 'kept';
    FlutterSecureStorage.setMockInitialValues(keystore);

    final result = await startOnBrokenDevice();

    expect([?result.startError, ...result.uncaught], isEmpty);
    expect(result.state, isA<SessionUnreachable>().having((s) => s.failure, 'failure', isA<StorageFailure>()));
    expect(keystore._values, {'guest.orders': 'kept'});
  });

  test('a damaged session record at the start is no session', () async {
    installed();
    secrets['cookies..index'] = '["api.example"]';
    secrets['cookies.api.example'] = '{"/":';

    final result = await startOnBrokenDevice();

    expect([?result.startError, ...result.uncaught], isEmpty);
    expect(result.state, isA<SignedOut>());
  });

  test('a keystore that cannot be wiped on the first start does not stop the app from starting', () async {
    FlutterSecureStorage.setMockInitialValues(_BrokenKeystore(wipes: true));

    final result = await startOnBrokenDevice();

    expect([?result.startError, ...result.uncaught], isEmpty);
    expect(result.state, isA<SignedOut>());
    // The wipe is still owed: the next start has to try it again.
    expect(File('${support.path}/installed').existsSync(), isFalse);
  });

  test('a disk that takes no marker does not stop the app from starting', () async {
    final notAFolder = File('${support.path}/file')..createSync();
    await expectLater(forgetSecretsOfAnOldInstall(const DeviceSecureStore(), Directory(notAFolder.path)), completes);
  });
}

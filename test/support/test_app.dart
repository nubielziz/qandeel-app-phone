import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override, ProviderListenable;
import 'package:imei_hub/core/antibot/human_check.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/environment.dart';
import 'package:imei_hub/core/launch/external_launcher.dart';
import 'package:imei_hub/core/network/dio_api_client.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/storage/json_store.dart';
import 'package:imei_hub/core/storage/secure_store.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';

import 'contract.dart';
import 'fake_api.dart';

/// The cookie the API sets on the app that asked for an emailed link.
Cookie linkCookie() => Cookie('__Host-gsm_store_link', 'browser')
  ..path = '/'
  ..secure = true
  ..httpOnly = true;

final class FakeHumanCheck implements HumanCheck {
  int asked = 0;

  /// Thrown instead of giving a token.
  Exception? failure;

  /// Waited for before a token is given.
  Future<void>? gate;

  @override
  Future<String> token() async {
    if (gate case final gate?) await gate;
    if (failure case final failure?) throw failure;
    return 'token-${++asked}';
  }
}

final class FakeLauncher implements ExternalLauncher {
  final List<Uri> tabs = [];
  final List<Uri> outside = [];
  bool succeeds = true;

  @override
  Future<bool> openInBrowserTab(Uri address) async {
    tabs.add(address);
    return succeeds;
  }

  @override
  Future<bool> openOutside(Uri address) async {
    outside.add(address);
    return succeeds;
  }
}

const testEnvironment = {
  'APP_ENV': 'development',
  'API_BASE_URL': 'https://api.example',
  'SHOP_ORIGIN': 'https://shop.example',
  'TURNSTILE_SITE_KEY': 'site-key',
  'MERCHANT_WHATSAPP': '+20 12 3456 7890',
};

/// The whole app without a screen: real providers, real network code, a [FakeApi] under it.
final class TestApp {
  TestApp({
    List<Override> overrides = const [],
    Map<String, String> environment = const {},
    DateTime Function()? clock,
  }) {
    final settings = AppEnvironment.fromValues({...testEnvironment, ...environment});
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        environmentProvider.overrideWithValue(settings),
        secureStoreProvider.overrideWithValue(secureStore),
        jsonStoreProvider.overrideWithValue(jsonStore),
        humanCheckProvider.overrideWithValue(human),
        externalLauncherProvider.overrideWithValue(launcher),
        if (clock != null) clockProvider.overrideWithValue(clock),
        apiClientProvider.overrideWith(
          (ref) => DioApiClient(
            baseUrl: settings.apiBaseUrl,
            shopOrigin: settings.shopOrigin,
            cookies: ref.watch(sessionCookiesProvider),
            signals: ref.watch(sessionSignalsProvider),
            adapter: api,
            wait: (_) async {},
          ),
        ),
        ...overrides,
      ],
    );
  }

  final FakeApi api = FakeApi();
  final MemorySecureStore secureStore = MemorySecureStore();
  final MemoryJsonStore jsonStore = MemoryJsonStore();
  final FakeHumanCheck human = FakeHumanCheck();
  final FakeLauncher launcher = FakeLauncher();
  late final ProviderContainer container;

  /// Puts the cookies of a session in the jar, as a sign-in answer would.
  Future<void> storeSession(AccountFamily family, {String csrf = 'csrf-1'}) async {
    final cookies = container.read(sessionCookiesProvider);
    await cookies.jar.saveFromResponse(cookies.apiBase, [
      Cookie('__Host-gsm_client_session', 'session')
        ..path = '/'
        ..secure = true
        ..httpOnly = true,
      Cookie(family == AccountFamily.client ? 'csrf_token_client' : 'csrf_token_store', csrf)
        ..path = '/'
        ..secure = true,
    ]);
  }

  /// Signs in an account of this family (the contract's example, changed by [account]) and waits until the session is there.
  Future<void> signIn(AccountFamily family, {Map<String, Object?> account = const {}}) async {
    final route = family == AccountFamily.client ? '/client/auth/me' : '/store/v1/me';
    final me = {...contractRoute('GET', route).example! as Map<String, dynamic>, ...account};
    api.reply('GET', route, me, headers: {'x-csrf-token': 'csrf-1'});
    await storeSession(family);
    await container.read(sessionControllerProvider.notifier).restore();
    if (container.read(sessionControllerProvider) case final state when state is! SignedIn) {
      throw StateError('Not signed in: $state');
    }
  }

  /// Keeps an auto-disposed provider alive for the test, as a screen would, and returns its value now.
  T watch<T>(ProviderListenable<T> provider) => container.listen(provider, (_, _) {}).read();
}

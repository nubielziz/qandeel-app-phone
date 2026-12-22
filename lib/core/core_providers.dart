import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/antibot/human_check.dart';
import 'package:imei_hub/core/environment.dart';
import 'package:imei_hub/core/idempotency/kept_keys.dart';
import 'package:imei_hub/core/launch/external_launcher.dart';
import 'package:imei_hub/core/links/app_link.dart';
import 'package:imei_hub/core/network/api_client.dart';
import 'package:imei_hub/core/network/dio_api_client.dart';
import 'package:imei_hub/core/network/session_cookies.dart';
import 'package:imei_hub/core/session/session_signals.dart';
import 'package:imei_hub/core/storage/access_tokens.dart';
import 'package:imei_hub/core/storage/json_store.dart';
import 'package:imei_hub/core/storage/secure_store.dart';

Never _missing(String name) => throw StateError('$name has no value: start the app through bootstrap()');

/// The build's settings. `bootstrap` gives the value.
final environmentProvider = Provider<AppEnvironment>((ref) => _missing('environmentProvider'));

/// The store of public data. `bootstrap` gives the value, because its folder is found asynchronously.
final jsonStoreProvider = Provider<JsonStore>((ref) => _missing('jsonStoreProvider'));

/// The anti-bot check. `bootstrap` gives the real one.
final humanCheckProvider = Provider<HumanCheck>((ref) => _missing('humanCheckProvider'));

final secureStoreProvider = Provider<SecureStore>((ref) => const DeviceSecureStore());

/// The orders a guest placed on this device.
final guestOrdersProvider = Provider<AccessTokens>((ref) => _accessTokens(ref, 'guest.orders'));

/// The tickets a guest opened on this device.
final guestTicketsProvider = Provider<AccessTokens>((ref) => _accessTokens(ref, 'guest.tickets'));

/// The keys of orders, invoices and top-ups without an answer.
final keptKeysProvider = Provider<KeptKeys>(
  (ref) => KeptKeys(ref.watch(secureStoreProvider), ref.watch(clockProvider)),
);

AccessTokens _accessTokens(Ref ref, String key) {
  final tokens = AccessTokens(ref.watch(secureStoreProvider), key, ref.watch(clockProvider));
  ref.onDispose(tokens.dispose);
  return tokens;
}

final externalLauncherProvider = Provider<ExternalLauncher>((ref) => UrlExternalLauncher());

/// Reads links into destinations of this shop, and writes the addresses of its website.
final appLinksProvider = Provider<AppLinks>((ref) => AppLinks(ref.watch(environmentProvider).shopOrigin));

/// The current time. Tests replace it.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final sessionSignalsProvider = Provider<SessionSignals>((ref) {
  final signals = SessionSignals();
  ref.onDispose(signals.dispose);
  return signals;
});

final sessionCookiesProvider = Provider<SessionCookies>(
  (ref) => SessionCookies(store: ref.watch(secureStoreProvider), apiBase: ref.watch(environmentProvider).apiBaseUrl),
);

/// Receives one line per request (method, path without ids, status, time, request id), or null for no log.
final requestLogProvider = Provider<void Function(String line)?>((ref) => null);

final apiClientProvider = Provider<ApiClient>((ref) {
  final environment = ref.watch(environmentProvider);
  return DioApiClient(
    baseUrl: environment.apiBaseUrl,
    shopOrigin: environment.shopOrigin,
    cookies: ref.watch(sessionCookiesProvider),
    signals: ref.watch(sessionSignalsProvider),
    log: ref.watch(requestLogProvider),
  );
});

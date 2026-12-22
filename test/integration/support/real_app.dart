import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override, ProviderListenable;
import 'package:imei_hub/core/antibot/human_check.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/environment.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/network/dio_api_client.dart';
import 'package:imei_hub/core/storage/json_store.dart';
import 'package:imei_hub/core/storage/secure_store.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';

import '../../support/test_app.dart' show FakeLauncher;
import 'local_backend.dart';

/// The whole app without a screen on the real network: one phone with its own address, cookies and stores.
final class RealApp {
  /// The app opened again on the same phone gets the [secureStore] and the [jsonStore] of the first time. [overrides] is what the
  /// screens need of the phone.
  RealApp({
    MemorySecureStore? secureStore,
    MemoryJsonStore? jsonStore,
    AppEnvironment? environment,
    List<Override> overrides = const [],
  }) : secureStore = secureStore ?? MemorySecureStore(),
       jsonStore = jsonStore ?? MemoryJsonStore() {
    final settings = environment ?? LocalBackend.instance.environment;
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        environmentProvider.overrideWithValue(settings),
        secureStoreProvider.overrideWithValue(this.secureStore),
        jsonStoreProvider.overrideWithValue(this.jsonStore),
        humanCheckProvider.overrideWithValue(const _DevelopmentCheck()),
        externalLauncherProvider.overrideWithValue(launcher),
        apiClientProvider.overrideWith(
          (ref) => DioApiClient(
            baseUrl: settings.apiBaseUrl,
            shopOrigin: settings.shopOrigin,
            cookies: ref.watch(sessionCookiesProvider),
            signals: ref.watch(sessionSignalsProvider),
            adapter: network,
          ),
        ),
        ...overrides,
      ],
    );
  }

  final MemorySecureStore secureStore;
  final MemoryJsonStore jsonStore;
  final FakeLauncher launcher = FakeLauncher();
  final PhoneNetwork network = PhoneNetwork();
  late final ProviderContainer container;

  SessionState get session => container.read(sessionControllerProvider);

  /// The session once the app has looked for a stored one.
  Future<SessionState> settled() => waitFor(sessionControllerProvider, (state) => state is! SessionRestoring);

  /// Signs in with the form's action. What comes next shows in [session].
  Future<void> submitPassword(String email, String password) async {
    await waitFor(sessionControllerProvider, (state) => state is SignedOut);
    await hold(passwordSignInProvider, passwordSignInProvider.notifier).submit(email, password);
  }

  /// Signs in and waits until the account is there.
  Future<void> signIn(TestAccount account) async {
    await submitPassword(account.email, account.password);
    if (session is! SignedIn) throw StateError('Not signed in: ${container.read(passwordSignInProvider)}');
  }

  /// The token of the emailed [link], read as the app reads a pasted one.
  T pasted<T extends AppDestination>(String link) => container.read(appLinksProvider).fromEmailedLink(link)! as T;

  /// Keeps [provider] alive for the test, as a screen would, and returns its value now.
  T watch<T>(ProviderListenable<T> provider) => container.listen(provider, (_, _) {}).read();

  /// The controller of [provider], which stays alive for the test as an open screen keeps it.
  N hold<N>(ProviderListenable<Object?> provider, ProviderListenable<N> notifier) {
    watch(provider);
    return container.read(notifier);
  }

  /// Waits until [provider] has a value that passes [test]. It stays watched for the rest of the test.
  Future<T> waitFor<T>(ProviderListenable<T> provider, bool Function(T value) test) {
    final found = Completer<T>();
    container.listen(provider, (_, value) {
      if (!found.isCompleted && test(value)) found.complete(value);
    }, fireImmediately: true);
    return found.future.timeout(
      const Duration(seconds: 20),
      onTimeout: () => throw TimeoutException('$provider still has ${container.read(provider)}'),
    );
  }

  /// The value of [provider] once it is read. Its failure is thrown.
  Future<T> loaded<T>(ProviderListenable<AsyncValue<T>> provider) async {
    final value = await waitFor(provider, (value) => !value.isLoading);
    if (value.error case final Failure failure) throw failure;
    return value.requireValue;
  }
}

final class _DevelopmentCheck implements HumanCheck {
  const _DevelopmentCheck();

  @override
  Future<String> token() async => LocalBackend.humanToken;
}

/// The real network with an address of its own for each app: the API counts its limits per address.
final class PhoneNetwork implements HttpClientAdapter {
  final HttpClientAdapter _network = HttpClientAdapter();
  final String _address = LocalBackend.freshAddress();
  ({String method, String path})? _lost;
  ({String path, Future<Object?> Function() run})? _meanwhile;

  /// The path of every request that left the phone.
  final List<String> paths = [];

  /// No connection: nothing leaves the phone.
  bool offline = false;

  /// How long every request is on its way first, as on a real network.
  Duration delay = Duration.zero;

  /// Loses the next answer to a [method] on a path that ends with [path]: the server does its work, the app sees a broken
  /// connection.
  void loseNextAnswer(String method, String path) => _lost = (method: method, path: path);

  /// Runs [meanwhile] once, after the server has answered a request on a path that ends with [path] and before the app hears of it.
  void beforeNextAnswer(String path, Future<Object?> Function() meanwhile) => _meanwhile = (path: path, run: meanwhile);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (offline) throw DioException.connectionError(requestOptions: options, reason: 'no connection');
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    paths.add(options.uri.path);
    options.headers['x-forwarded-for'] = _address;
    final answer = await _network.fetch(options, requestStream, cancelFuture);
    if (_meanwhile case (:final path, :final run) when options.uri.path.endsWith(path)) {
      _meanwhile = null;
      await run();
    }
    if (_lost case (:final method, :final path) when options.method == method && options.uri.path.endsWith(path)) {
      _lost = null;
      await answer.stream.drain<void>();
      throw DioException.connectionError(requestOptions: options, reason: 'the answer was lost');
    }
    return answer;
  }

  @override
  void close({bool force = false}) => _network.close(force: force);
}

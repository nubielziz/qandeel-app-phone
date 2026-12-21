import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';

void main() {
  late TestApp app;
  setUp(() => app = TestApp());

  SessionState state() => app.container.read(sessionControllerProvider);
  SessionController controller() => app.container.read(sessionControllerProvider.notifier);

  test('starts signed out without asking the API when no session is stored', () async {
    expect(state(), isA<SessionRestoring>());
    await pumpEventQueue();
    expect(state(), isA<SignedOut>());
    expect(app.api.requests, isEmpty);
  });

  test('restores each family from its own route', () async {
    await app.signIn(AccountFamily.client);
    expect(app.container.read(accountScopeOrNullProvider)?.isMerchant, isTrue);
    app = TestApp();
    await app.signIn(AccountFamily.store);
    expect(app.container.read(accountScopeOrNullProvider)?.isMerchant, isFalse);
  });

  test('keeps the session while the API cannot be reached, and tries again', () async {
    await app.storeSession(AccountFamily.store);
    app.api
      ..problem('GET', '/store/v1/me', 500, 'INTERNAL_ERROR')
      ..example('GET', '/store/v1/me');
    await controller().restore();
    expect(state(), isA<SessionUnreachable>());
    await controller().restore();
    expect(state(), isA<SignedIn>());
  });

  test('forgets a cookie the API no longer accepts, but keeps the link cookie', () async {
    await app.storeSession(AccountFamily.store);
    final cookies = app.container.read(sessionCookiesProvider);
    await cookies.jar.saveFromResponse(cookies.apiBase, [linkCookie()]);
    app.api.problem('GET', '/store/v1/me', 403, 'RANK_NOT_ALLOWED');
    await controller().restore();
    expect(state(), isA<SignedOut>());
    expect(await cookies.csrfToken(), isNull);
    final left = await cookies.jar.loadForRequest(cookies.apiBase);
    expect(left.map((c) => c.name), ['__Host-gsm_store_link']);
  });

  test('ends when any private route answers that the session is over', () async {
    await app.signIn(AccountFamily.store);
    app.container.read(sessionSignalsProvider).end(const ApiFailure(status: 401, code: ApiCodes.unauthorized));
    expect(state(), isA<SignedOut>().having((s) => s.endedBy?.code, 'endedBy', 'UNAUTHORIZED'));
    expect(app.container.read(accountScopeOrNullProvider), isNull);
  });

  test('signs out on the device even when the server does not answer', () async {
    await app.signIn(AccountFamily.store);
    app.api.on('POST', '/client/auth/logout', (_) => FakeReply.unreachable());
    await controller().signOut();
    expect(state(), isA<SignedOut>().having((s) => s.endedBy, 'endedBy', isNull));
    expect(await app.container.read(sessionCookiesProvider).family(), isNull);
  });
}

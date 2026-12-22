import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/profile_changes.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';

import '../../../support/contract.dart';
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

  test('says why a stored session is over', () async {
    for (final (status, code) in [(401, 'UNAUTHORIZED'), (403, 'ACCOUNT_SUSPENDED')]) {
      app = TestApp();
      await app.storeSession(AccountFamily.store);
      app.api.problem('GET', '/store/v1/me', status, code);
      await expectLater(controller().opened(), throwsA(isA<ApiFailure>().having((f) => f.code, 'code', code)));
      expect(state(), isA<SignedOut>().having((s) => s.endedBy?.code, 'endedBy', code));
      await pumpEventQueue();
      expect(await app.container.read(sessionCookiesProvider).csrfToken(), isNull);
    }
  });

  test('a refused read of the session before keeps the cookies of the new sign-in', () async {
    await app.signIn(AccountFamily.store);
    final slow = Completer<FakeReply>();
    app.api
      ..on('GET', '/store/v1/me', (_) => slow.future)
      ..on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
    final reading = controller().reloadAccount();
    await pumpEventQueue();
    await controller().signOut();
    await app.storeSession(AccountFamily.store, csrf: 'csrf-2');
    controller().pending(SignInStep.code);
    slow.complete(problemReply(401, 'UNAUTHORIZED'));
    await reading;
    expect(state(), isA<SignInPending>());
    expect(await app.container.read(sessionCookiesProvider).csrfToken(), 'csrf-2');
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

  group('a profile change', () {
    Map<String, dynamic> me(Map<String, Object?> changes) => {
      ...contractRoute('GET', '/store/v1/me').example! as Map<String, dynamic>,
      ...changes,
    };

    test('sends only what changed to the route of the family, and the answer is the account', () async {
      await app.signIn(AccountFamily.store);
      app.api.reply('PATCH', '/store/v1/me', me({'phone': '', 'marketingOptIn': false}));
      final updated = await controller().updateProfile(const ProfileChanges(phone: '', marketingOptIn: false));
      expect(app.api.sent('PATCH', '/store/v1/me').single.body, {'phone': '', 'marketingOptIn': false});
      expect(updated.marketingOptIn, isFalse);
      expect(app.container.read(accountProvider), updated);

      app = TestApp();
      await app.signIn(AccountFamily.client);
      app.api.example('PATCH', '/client/profile');
      await controller().updateProfile(
        const ProfileChanges(name: 'N', phone: '1', country: 'JO', company: 'C', address: 'A', taxId: 'T'),
      );
      expect(app.api.sent('PATCH', '/client/profile').single.body, {
        'name': 'N',
        'phone': '1',
        'country': 'JO',
        'company': 'C',
        'address': 'A',
        'taxId': 'T',
      });
    });

    test('a refusal changes nothing and does not hold up the next change', () async {
      await app.signIn(AccountFamily.store);
      final before = app.container.read(accountProvider);
      app.api
        ..problem('PATCH', '/store/v1/me', 422, 'VALIDATION_FAILED')
        ..reply('PATCH', '/store/v1/me', me({'name': 'Second'}));
      final first = controller().updateProfile(const ProfileChanges(name: 'First'));
      final second = controller().updateProfile(const ProfileChanges(name: 'Second'));
      await expectLater(first, throwsA(isA<ApiFailure>()));
      expect(app.container.read(accountProvider), before);
      expect((await second).name, 'Second');
    });

    test('changes run one after the other, so the last one wins', () async {
      await app.signIn(AccountFamily.store);
      final slow = Completer<FakeReply>();
      app.api
        ..on('PATCH', '/store/v1/me', (_) => slow.future)
        ..reply('PATCH', '/store/v1/me', me({'currency': 'EUR'}));
      final first = controller().updateProfile(const ProfileChanges(currency: 'GBP'));
      final second = controller().updateProfile(const ProfileChanges(currency: 'EUR'));
      await pumpEventQueue();
      expect(app.api.sent('PATCH', '/store/v1/me'), hasLength(1));
      slow.complete(FakeReply(200, me({'currency': 'GBP'})));
      await Future.wait([first, second]);
      expect(app.container.read(accountProvider)?.currency, 'EUR');
    });

    test('a change that waited is not sent for the next account', () async {
      await app.signIn(AccountFamily.store);
      final slow = Completer<FakeReply>();
      app.api.on('PATCH', '/store/v1/me', (_) => slow.future);
      final first = controller().updateProfile(const ProfileChanges(name: 'First'));
      final waiting = controller().updateProfile(const ProfileChanges(name: 'Second'));
      await pumpEventQueue();
      await app.signIn(AccountFamily.store, account: {'id': 99});
      slow.complete(FakeReply(200, me({'name': 'First'})));
      await first;
      await expectLater(waiting, throwsA(isA<CancelledFailure>()));
      expect(app.api.sent('PATCH', '/store/v1/me'), hasLength(1));
      expect(app.container.read(accountProvider)?.id, 99);
    });

    test('a read that started before the change does not bring the old profile back', () async {
      await app.signIn(AccountFamily.store);
      final slow = Completer<FakeReply>();
      app.api
        ..on('GET', '/store/v1/me', (_) => slow.future)
        ..reply('PATCH', '/store/v1/me', me({'name': 'New'}));
      final read = controller().reloadAccount();
      await controller().updateProfile(const ProfileChanges(name: 'New'));
      slow.complete(FakeReply(200, me({'name': 'Old'})));
      await read;
      expect(app.container.read(accountProvider)?.name, 'New');
    });
  });
}

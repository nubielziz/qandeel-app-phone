import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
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

  test('coming back to the app tries again by itself while the session cannot be reached', () async {
    void report({required bool active}) => app.container.read(appActiveProvider.notifier).report(active: active);
    await app.storeSession(AccountFamily.store);
    app.api
      ..problem('GET', '/store/v1/me', 500, 'INTERNAL_ERROR')
      ..example('GET', '/store/v1/me');
    app.watch(sessionControllerProvider);
    await pumpEventQueue();
    expect(state(), isA<SessionUnreachable>());

    report(active: false);
    await pumpEventQueue();
    expect(state(), isA<SessionUnreachable>());
    report(active: true);
    await pumpEventQueue();
    expect(state(), isA<SignedIn>());
    report(active: false);
    report(active: true);
    await pumpEventQueue();
    expect(app.api.sent('GET', '/store/v1/me'), hasLength(2));
  });

  test('an account that cannot be read is no sign-out, and is asked for again', () async {
    final account = contractRoute('GET', '/store/v1/me').example! as Map<String, dynamic>;
    await app.storeSession(AccountFamily.store);
    app.api
      ..reply('GET', '/store/v1/me', {...account, 'createdAt': 'yesterday'})
      ..reply('GET', '/store/v1/me', account);
    await controller().restore();
    expect(state(), isA<SessionUnreachable>().having((s) => s.failure, 'failure', isA<InvalidResponseFailure>()));
    await controller().restore();
    expect(state(), isA<SignedIn>());
  });

  test('a locked device is no sign-out: the stored session is there once it is unlocked', () async {
    final before = TestApp();
    await before.storeSession(AccountFamily.store);
    app.secureStore
      ..values.addAll(before.secureStore.values)
      ..isLocked = true;
    app.api.example('GET', '/store/v1/me');
    await controller().restore();
    expect(state(), isA<SessionUnreachable>().having((s) => s.failure, 'failure', isA<StorageFailure>()));
    expect(app.api.requests, isEmpty);

    app.secureStore.isLocked = false;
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

  test('an account answer that arrives after the sign-out brings no token of that session back', () async {
    await app.signIn(AccountFamily.store);
    final slow = Completer<FakeReply>();
    app.api
      ..on('GET', '/store/v1/me', (_) => slow.future)
      ..on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
    final reading = controller().reloadAccount();
    await pumpEventQueue();
    await controller().signOut();
    slow.complete(FakeReply(200, contractRoute('GET', '/store/v1/me').example, const {'x-csrf-token': 'csrf-1'}));
    await reading;
    expect(await app.container.read(sessionCookiesProvider).csrfToken(), isNull);
    expect(state(), isA<SignedOut>().having((s) => s.endedBy, 'endedBy', isNull));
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

  group('a sign-out', () {
    /// The app as it finds itself after it was closed.
    Future<TestApp> startedAgain() async {
      final next = TestApp()..secureStore.values.addAll(app.secureStore.values);
      next.api.example('GET', '/store/v1/me');
      next.watch(sessionControllerProvider);
      await pumpEventQueue();
      return next;
    }

    Future<List<String>> cookiesOf(TestApp app) async {
      final cookies = app.container.read(sessionCookiesProvider);
      return [for (final cookie in await cookies.jar.loadForRequest(cookies.apiBase)) cookie.name];
    }

    test('counts from the tap: an app that is closed before the server answers starts signed out', () async {
      await app.signIn(AccountFamily.store);
      final cookies = app.container.read(sessionCookiesProvider);
      await cookies.jar.saveFromResponse(cookies.apiBase, [linkCookie()]);
      final leaving = Completer<FakeReply>();
      app.api
        ..on('POST', '/client/auth/logout', (_) => leaving.future)
        ..reply('GET', '/store/v1/me', '{}', headers: {'set-cookie': 'edge=1; Path=/; Secure'});
      final done = controller().signOut();
      await pumpEventQueue();
      final sent = app.api.sent('POST', '/client/auth/logout').single;
      expect(sent.headers['cookie'], contains('__Host-gsm_client_session=session'));
      expect(sent.headers['x-csrf-token'], 'csrf-1');

      // Another answer sets a cookie meanwhile.
      await app.container.read(apiClientProvider).get('/store/v1/me', decode: (json) => json);
      final next = await startedAgain();
      expect(next.container.read(sessionControllerProvider), isA<SignedOut>());
      expect(await cookiesOf(next), ['__Host-gsm_store_link']);

      leaving.complete(FakeReply(204, null));
      await done;
      expect(await cookiesOf(app), ['__Host-gsm_store_link']);
    });

    test('that is asked for twice is one, and a session opened after it stays', () async {
      await app.signIn(AccountFamily.store);
      final answers = [Completer<FakeReply>(), Completer<FakeReply>()];
      for (final answer in answers) {
        app.api.on('POST', '/client/auth/logout', (_) => answer.future);
      }
      final first = controller().signOut();
      final second = controller().signOut();
      await pumpEventQueue();
      answers.first.complete(FakeReply(204, null));
      await Future.wait([first, second]);
      expect(app.api.sent('POST', '/client/auth/logout'), hasLength(1));

      await app.storeSession(AccountFamily.store, csrf: 'csrf-2');
      await controller().opened();
      await pumpEventQueue();
      expect(state(), isA<SignedIn>());
      expect(await app.container.read(sessionCookiesProvider).csrfToken(), 'csrf-2');

      // The next session has a sign-out of its own.
      answers.last.complete(FakeReply(204, null));
      await controller().signOut();
      expect(app.api.sent('POST', '/client/auth/logout'), hasLength(2));
      expect(state(), isA<SignedOut>());
    });
  });

  group('reading the account again', () {
    Map<String, dynamic> named(String name) => {
      ...contractRoute('GET', '/store/v1/me').example! as Map<String, dynamic>,
      'name': name,
    };

    test('takes no answer of an earlier call over one of a later call', () async {
      await app.signIn(AccountFamily.store);
      final answers = {
        for (final name in ['First', 'Second', 'Third']) name: Completer<FakeReply>(),
      };
      for (final answer in answers.values) {
        app.api.on('GET', '/store/v1/me', (_) => answer.future);
      }
      final reads = [for (final _ in answers.keys) controller().reloadAccount()];
      await pumpEventQueue();
      String? name() => app.container.read(accountProvider)?.name;
      for (final (answered, shown) in [('Second', 'Second'), ('First', 'Second'), ('Third', 'Third')]) {
        answers[answered]!.complete(FakeReply(200, named(answered)));
        await pumpEventQueue();
        expect(name(), shown);
      }
      expect(await Future.wait(reads), [null, null, null]);
    });

    test('tells nobody of an account that is the same, and says why it failed', () async {
      await app.signIn(AccountFamily.store);
      final states = <SessionState>[];
      app.container.listen(sessionControllerProvider, (_, state) => states.add(state));
      expect(await controller().reloadAccount(), isNull);
      app.api.problem('GET', '/store/v1/me', 500, 'INTERNAL_ERROR');
      expect(await controller().reloadAccount(), isA<ApiFailure>());
      expect(states, isEmpty);
      expect(app.api.sent('GET', '/store/v1/me'), hasLength(3));
    });

    test('asks nothing while nobody is signed in, so a sign-in keeps waiting for its next step', () async {
      await app.storeSession(AccountFamily.store);
      controller().pending(SignInStep.code);
      expect(await controller().reloadAccount(), isNull);
      expect(app.api.requests, isEmpty);
      expect(state(), isA<SignInPending>());
    });
  });

  test('a read that the sign-out overtakes on the server is not told as the end of the session', () async {
    await app.signIn(AccountFamily.store);
    final leaving = Completer<FakeReply>();
    app.api
      ..on('POST', '/client/auth/logout', (_) => leaving.future)
      ..problem('GET', '/store/v1/me', 401, 'UNAUTHORIZED');
    final states = <SessionState>[];
    app.container.listen(sessionControllerProvider, (_, state) => states.add(state));

    final signingOut = controller().signOut();
    await controller().reloadAccount();
    expect(states, isEmpty);
    leaving.complete(FakeReply(204, null));
    await signingOut;
    expect(states.single, isA<SignedOut>().having((s) => s.endedBy, 'endedBy', isNull));

    // The next session can be ended again.
    await app.signIn(AccountFamily.store);
    app.container.read(sessionSignalsProvider).end(const ApiFailure(status: 401, code: ApiCodes.unauthorized));
    expect(state(), isA<SignedOut>().having((s) => s.endedBy?.code, 'endedBy', 'UNAUTHORIZED'));
  });

  test('signs out also on a device that refuses its secure store', () async {
    await app.signIn(AccountFamily.store);
    app.api.on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
    app.secureStore.isLocked = true;
    await controller().signOut();
    expect(state(), isA<SignedOut>());
    expect(app.api.sent('POST', '/client/auth/logout'), hasLength(1));
    expect(await app.container.read(sessionCookiesProvider).csrfToken(), isNull);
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

    test('without an answer counts when the account has it by now, and only then', () async {
      await app.signIn(AccountFamily.store);
      app.api
        ..on('PATCH', '/store/v1/me', (_) => FakeReply.unreachable())
        ..reply('GET', '/store/v1/me', me({'name': 'New', 'phone': ''}));
      final saved = await controller().updateProfile(const ProfileChanges(name: 'New', phone: ''));
      expect(saved.name, 'New');
      expect(app.container.read(accountProvider), saved);
      expect(app.api.sent('PATCH', '/store/v1/me'), hasLength(1), reason: 'a write is never repeated');

      const another = ProfileChanges(name: 'Newer');
      await expectLater(controller().updateProfile(another), throwsA(isA<NetworkFailure>()));
      expect(app.container.read(accountProvider)?.name, 'New');

      app.api.problem('GET', '/store/v1/me', 500, 'INTERNAL_ERROR');
      await expectLater(controller().updateProfile(another), throwsA(isA<NetworkFailure>()));
    });

    test('that was refused does not read the account again', () async {
      await app.signIn(AccountFamily.store);
      app.api.problem('PATCH', '/store/v1/me', 422, 'VALIDATION_FAILED');
      final reads = app.api.sent('GET', '/store/v1/me').length;
      await expectLater(controller().updateProfile(const ProfileChanges(name: 'N')), throwsA(isA<ApiFailure>()));
      expect(app.api.sent('GET', '/store/v1/me'), hasLength(reads));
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

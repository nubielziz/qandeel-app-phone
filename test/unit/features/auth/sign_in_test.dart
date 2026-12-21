import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/domain/sign_in.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'auth_support.dart';

const signInRoute = '/client/auth/sign-in';
const codeRoute = '/client/auth/2fa';
const changeRoute = '/client/auth/password/change';
const password = 'Orchard-Lantern-8841';

Map<String, Object?> signInAnswer(String next) => {
  ...contractRoute('POST', signInRoute).example! as Map<String, dynamic>,
  'next': next,
};

List<String> wrongBoxes(ActionState<void> state) => [
  for (final field in (state.failure! as ValidationFailure).fields) '${field.field}:${field.code}',
];

void main() {
  group('password sign-in', () {
    Future<ActionState<void>> submit(TestApp app, {String email = 'sam@example.com', String typed = password}) async {
      app.watch(passwordSignInProvider);
      await app.container.read(passwordSignInProvider.notifier).submit(email, typed);
      return app.container.read(passwordSignInProvider);
    }

    test('signs in an account of either family, with the address trimmed and the password as typed', () async {
      for (final family in AccountFamily.values) {
        final app = await visitorApp();
        opensSession(app, signInRoute, family, body: signInAnswer('done'));
        readsAccount(app, family);
        expect(await submit(app, email: ' sam@example.com ', typed: ' $password '), isA<ActionDone<void>>());
        expect((sessionOf(app) as SignedIn).account.family, family);
        final request = app.api.sent('POST', signInRoute).single;
        expect(request.body, {'email': 'sam@example.com', 'password': ' $password '});
        expect(request.headers['x-turnstile-token'], 'token-1');
      }
    });

    test('waits for the two-step code or the new password the answer asks for, without reading the account', () async {
      for (final (next, step) in [('totp', SignInStep.code), ('password', SignInStep.newPassword)]) {
        final app = await visitorApp();
        opensSession(app, signInRoute, AccountFamily.client, body: signInAnswer(next));
        expect(await submit(app), isA<ActionDone<void>>());
        expect((sessionOf(app) as SignInPending).step, step);
        expect(app.api.requests, hasLength(1));
      }
    });

    test('refuses a step it does not know', () async {
      final app = await visitorApp();
      app.api.reply('POST', signInRoute, signInAnswer('passkey'));
      expect((await submit(app)).failure, isA<InvalidResponseFailure>());
      expect(sessionOf(app), isA<SignedOut>());
    });

    test('fails when the account cannot be read afterwards', () async {
      final app = await visitorApp();
      opensSession(app, signInRoute, AccountFamily.store, body: signInAnswer('done'));
      app.api.problem('GET', '/store/v1/me', 500, 'INTERNAL_ERROR');
      expect(((await submit(app)).failure! as ApiFailure).status, 500);
      expect(sessionOf(app), isA<SessionUnreachable>());
    });

    test('asks for an address with an @ and for a password before anything is sent', () async {
      final app = await visitorApp();
      expect(wrongBoxes(await submit(app, email: 'sam', typed: '')), ['email:required', 'password:required']);
      expect(app.api.requests, isEmpty);
      expect(app.human.asked, 0);
    });

    test('says one sentence for a wrong password, and leaves the session that was there', () async {
      final app = TestApp();
      await app.signIn(AccountFamily.store);
      app.api.problem('POST', signInRoute, 401, 'UNAUTHORIZED');
      final failure = (await submit(app)).failure! as ApiFailure;
      expect(failure.code, wrongCredentialsCode);
      expect(failureText(failure), 'The email or password is incorrect.');
      expect(sessionOf(app), isA<SignedIn>());
    });

    test('keeps the wait of a rate limit', () async {
      final app = await visitorApp();
      app.api.problem('POST', signInRoute, 429, 'RATE_LIMITED', headers: {'retry-after': '40'});
      final failure = (await submit(app)).failure! as ApiFailure;
      expect(failure.retryAfter, const Duration(seconds: 40));
    });

    test('sends nothing without the human check, and asks it again for every attempt', () async {
      final app = await visitorApp();
      app.human.failure = const HumanCheckFailure();
      expect((await submit(app)).failure, isA<HumanCheckFailure>());
      expect(app.api.requests, isEmpty);

      app.human.failure = null;
      app.api.problem('POST', signInRoute, 403, 'TURNSTILE_FAILED');
      await submit(app);
      await submit(app);
      expect(app.api.sent('POST', signInRoute).map((r) => r.headers['x-turnstile-token']), ['token-1', 'token-2']);
    });

    test('sends once on a double tap', () async {
      final app = await visitorApp();
      opensSession(app, signInRoute, AccountFamily.store, body: signInAnswer('totp'));
      app.watch(passwordSignInProvider);
      final controller = app.container.read(passwordSignInProvider.notifier);
      await Future.wait([
        controller.submit('sam@example.com', password),
        controller.submit('sam@example.com', password),
      ]);
      expect(app.api.sent('POST', signInRoute), hasLength(1));
    });
  });

  group('two-step code', () {
    Future<ActionState<void>> submit(TestApp app, [String typed = '123456']) async {
      app.watch(signInCodeProvider);
      await app.container.read(signInCodeProvider.notifier).submit(typed);
      return app.container.read(signInCodeProvider);
    }

    test('reads 6 digits, typed with spaces, dashes or in Arabic', () {
      for (final typed in ['123456', ' 123 456 ', '123-456', '\u0661\u0662\u0663\u0664\u0665\u0666']) {
        expect(readCode(typed), '123456', reason: typed);
      }
      for (final typed in ['', '12345', '1234567', '12345a', '123.456']) {
        expect(readCode(typed), isNull, reason: typed);
      }
    });

    test('sends the digits and signs in', () async {
      final app = await pendingApp(SignInStep.code);
      app.api.reply('POST', codeRoute, null);
      readsAccount(app, AccountFamily.store);
      expect(await submit(app, '123 456'), isA<ActionDone<void>>());
      expect(app.api.sent('POST', codeRoute).single.body, {'code': '123456'});
      expect(sessionOf(app), isA<SignedIn>());
    });

    test('sends nothing that is not a code', () async {
      final app = await pendingApp(SignInStep.code);
      expect(wrongBoxes(await submit(app, '12 34')), ['code:code_shape']);
      expect(app.api.requests, isEmpty);
    });

    test('says that a wrong code is wrong and stays on the step', () async {
      final app = await pendingApp(SignInStep.code);
      app.api.problem('POST', codeRoute, 422, 'VALIDATION_FAILED', errors: [(field: 'code', code: 'invalid')]);
      final failure = (await submit(app)).failure! as ApiFailure;
      expect(fieldText(failure.field('code')!), 'That code is not right. Check the app and try again.');
      expect(sessionOf(app), isA<SignInPending>());
    });

    test('lands on signed out when the pending session is over', () async {
      final app = await pendingApp(SignInStep.code);
      app.api.problem('POST', codeRoute, 401, 'UNAUTHORIZED');
      expect(((await submit(app)).failure! as ApiFailure).status, 401);
      expect(sessionOf(app), isA<SignedOut>());
    });

    test('keeps the step on a rate limit', () async {
      final app = await pendingApp(SignInStep.code);
      app.api.problem('POST', codeRoute, 429, 'RATE_LIMITED', headers: {'retry-after': '60'});
      expect(((await submit(app)).failure! as ApiFailure).retryAfter, const Duration(minutes: 1));
      expect(sessionOf(app), isA<SignInPending>());
    });

    test('is dropped by a sign-out while it runs', () async {
      final app = await pendingApp(SignInStep.code);
      final answer = holds(app, codeRoute);
      final running = submit(app);
      await pumpEventQueue();
      await signOut(app);
      answer.complete(FakeReply(204, null));
      expect(await running, isA<ActionIdle<void>>());
      expect(sessionOf(app), isA<SignedOut>());
      expect(app.api.sent('GET', '/store/v1/me'), isEmpty);
    });

    test('sends once on a double tap', () async {
      final app = await pendingApp(SignInStep.code);
      app.api.reply('POST', codeRoute, null);
      readsAccount(app, AccountFamily.store);
      await Future.wait([submit(app), submit(app)]);
      expect(app.api.sent('POST', codeRoute), hasLength(1));
    });
  });

  group('new password in place of a temporary one', () {
    Future<ActionState<void>> submit(TestApp app, {String first = password, String? second}) async {
      app.watch(newPasswordProvider);
      await app.container.read(newPasswordProvider.notifier).submit(first, second ?? first);
      return app.container.read(newPasswordProvider);
    }

    Map<String, Object?> changed(String next) => {'next': next};

    test('signs in, or goes on to the two-step code', () async {
      for (final family in AccountFamily.values) {
        final app = await pendingApp(SignInStep.newPassword);
        opensSession(app, changeRoute, family, body: changed('done'));
        readsAccount(app, family);
        expect(await submit(app), isA<ActionDone<void>>());
        expect(app.api.sent('POST', changeRoute).single.body, {'password': password});
        expect(sessionOf(app), isA<SignedIn>());
      }
      final app = await pendingApp(SignInStep.newPassword);
      app.api.reply('POST', changeRoute, changed('totp'));
      await submit(app);
      expect((sessionOf(app) as SignInPending).step, SignInStep.code);
    });

    test('refuses a step it cannot lead to', () async {
      for (final next in ['password', 'passkey']) {
        final app = await pendingApp(SignInStep.newPassword);
        app.api.reply('POST', changeRoute, changed(next));
        expect((await submit(app)).failure, isA<InvalidResponseFailure>(), reason: next);
      }
    });

    test('sends nothing while the boxes differ or the password is too weak', () async {
      final app = await pendingApp(SignInStep.newPassword);
      expect(wrongBoxes(await submit(app, second: '${password}x')), ['confirm:passwords_differ']);
      expect(wrongBoxes(await submit(app, first: 'short')), ['password:password_length']);
      expect(app.api.requests, isEmpty);
    });

    test('keeps the step when the server refuses the password', () async {
      final app = await pendingApp(SignInStep.newPassword);
      app.api.problem('POST', changeRoute, 422, 'WEAK_PASSWORD', errors: [(field: 'password', code: 'WEAK_PASSWORD')]);
      expect(((await submit(app)).failure! as ApiFailure).code, ApiCodes.weakPassword);
      expect(sessionOf(app), isA<SignInPending>());
    });

    test('lands on signed out when the pending session is over', () async {
      final app = await pendingApp(SignInStep.newPassword);
      app.api.problem('POST', changeRoute, 401, 'UNAUTHORIZED');
      expect((await submit(app)).failure, isA<ApiFailure>());
      expect(sessionOf(app), isA<SignedOut>());
    });

    test('is dropped by a sign-out while it runs', () async {
      final app = await pendingApp(SignInStep.newPassword);
      final answer = holds(app, changeRoute);
      final running = submit(app);
      await pumpEventQueue();
      await signOut(app);
      answer.complete(FakeReply(200, changed('done')));
      expect(await running, isA<ActionIdle<void>>());
      expect(sessionOf(app), isA<SignedOut>());
    });
  });
}

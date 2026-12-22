import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/domain/link_exchange.dart';
import 'package:imei_hub/features/auth/domain/person_details.dart';
import 'package:imei_hub/features/auth/domain/sign_in.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'auth_support.dart';

const magicLinkRoute = '/store/v1/auth/magic-link';
const forgotRoute = '/client/auth/password/forgot';
const exchangeRoute = '/store/v1/auth/verify';
const resetRoute = '/client/auth/password/reset';
const verifyRoute = '/client/auth/verify-email';
const resendRoute = '/client/auth/verify-email/resend';
const finishRoute = '/store/v1/auth/sign-up/finish';
const password = 'Orchard-Lantern-8841';

Map<String, Object?> exchanged([Map<String, Object?> changes = const {}]) => {
  ...contractRoute('POST', exchangeRoute).example! as Map<String, dynamic>,
  'claimedOrders': 0,
  ...changes,
};

const pendingDetails = {'firstName': 'Sam', 'lastName': 'Hamdan', 'country': 'GB', 'phone': '+44 20 7946 0000'};

void main() {
  group('asking for a link', () {
    final requests = {magicLinkRoute: signInLinkRequestProvider, forgotRoute: passwordLinkRequestProvider};

    for (final MapEntry(key: route, value: provider) in requests.entries) {
      group(route, () {
        Future<ActionState<String>> submit(TestApp app, [String email = ' sam@example.com ']) async {
          app.watch(provider);
          await app.container.read(provider.notifier).submit(email);
          return app.container.read(provider);
        }

        test('keeps only the address it asked for, until another one is wanted', () async {
          final app = await visitorApp();
          app.api.reply('POST', route, null);
          expect((await submit(app) as ActionDone<String>).value, 'sam@example.com');
          final request = app.api.sent('POST', route).single;
          expect(request.body, {'email': 'sam@example.com'});
          expect(request.headers['x-turnstile-token'], 'token-1');
          app.container.read(provider.notifier).reset();
          expect(app.container.read(provider), isA<ActionIdle<String>>());
        });

        test('sends nothing without an address or without the human check', () async {
          final app = await visitorApp();
          final failure = (await submit(app, 'sam')).failure! as ValidationFailure;
          expect(failure.fields.single.field, 'email');
          expect(app.human.asked, 0);
          app.human.failure = const HumanCheckFailure();
          expect((await submit(app)).failure, isA<HumanCheckFailure>());
          expect(app.api.requests, isEmpty);
        });

        test('keeps the wait of a rate limit, and sends once on a double tap', () async {
          final app = await visitorApp();
          app.api.problem('POST', route, 429, 'RATE_LIMITED', headers: {'retry-after': '90'});
          final first = submit(app);
          final second = submit(app);
          await Future.wait([first, second]);
          final failure = app.container.read(provider).failure! as ApiFailure;
          expect(failure.retryAfter, const Duration(seconds: 90));
          expect(app.api.sent('POST', route), hasLength(1));
        });
      });
    }
  });

  group('sign-in link', () {
    Future<ActionState<LinkExchange>> submit(TestApp app, {bool claim = true}) async {
      app.watch(linkSignInProvider);
      await app.container.read(linkSignInProvider.notifier).submit('link-token', claimGuestOrders: claim);
      return app.container.read(linkSignInProvider);
    }

    Future<LinkExchange> exchange(Map<String, Object?> changes) async {
      final app = await visitorApp();
      app.api.example('GET', '/store/v1/config');
      opensSession(app, exchangeRoute, AccountFamily.store, body: exchanged(changes));
      readsAccount(app, AccountFamily.store);
      return (await submit(app) as ActionDone<LinkExchange>).value;
    }

    test('signs in and asks to claim the guest orders unless told otherwise', () async {
      final app = await visitorApp();
      opensSession(app, exchangeRoute, AccountFamily.store, body: exchanged({'claimedOrders': 2}));
      readsAccount(app, AccountFamily.store);
      final done = await submit(app) as ActionDone<LinkExchange>;
      expect(done.value.claimedOrders, 2);
      expect(done.value.next, SignInNext.done);
      expect(sessionOf(app), isA<SignedIn>());
      await submit(app, claim: false);
      expect(app.api.sent('POST', exchangeRoute).map((r) => r.body), [
        {'token': 'link-token', 'claimGuestOrders': true},
        {'token': 'link-token', 'claimGuestOrders': false},
      ]);
    });

    test('says when claiming was busy', () async {
      expect((await exchange({'claimSkipped': 'busy'})).claimBusy, isTrue);
      expect((await exchange({})).claimBusy, isFalse);
    });

    test('names the account when this app did not ask for the link', () async {
      final elsewhere = await exchange({'requestedHere': false, 'maskedEmail': 's***@example.com'});
      expect(elsewhere.openedFor, 's***@example.com');
      expect((await exchange({'requestedHere': true})).openedFor, isNull);
      expect((await exchange({'requestedHere': false, 'maskedEmail': ''})).openedFor, isNull);
    });

    test('gives the details that are still to be confirmed, with an offered country only', () async {
      final offered = await exchange({'passwordSet': false, 'pendingDetails': pendingDetails});
      expect(
        offered.unfinished,
        const PersonDetails(firstName: 'Sam', lastName: 'Hamdan', country: 'GB', phone: '+44 20 7946 0000'),
      );
      final elsewhere = await exchange({
        'passwordSet': false,
        'pendingDetails': {...pendingDetails, 'country': 'FR'},
      });
      expect(elsewhere.unfinished?.country, '');
      expect((await exchange({'passwordSet': true, 'pendingDetails': pendingDetails})).unfinished, isNull);
      expect((await exchange({})).unfinished, isNull);
    });

    test('goes on to the two-step code and keeps the result meanwhile', () async {
      final app = await visitorApp();
      opensSession(app, exchangeRoute, AccountFamily.store, body: exchanged({'next': 'totp', 'claimedOrders': 1}));
      final done = await submit(app) as ActionDone<LinkExchange>;
      expect(done.value.claimedOrders, 1);
      expect((sessionOf(app) as SignInPending).step, SignInStep.code);
      expect(app.api.requests, hasLength(1));
    });

    test('refuses a step a link cannot ask for', () async {
      for (final next in ['password', 'passkey']) {
        final app = await visitorApp();
        app.api.reply('POST', exchangeRoute, exchanged({'next': next}));
        expect((await submit(app)).failure, isA<InvalidResponseFailure>(), reason: next);
        expect(sessionOf(app), isA<SignedOut>());
      }
    });

    test('refuses it also while the session of the device cannot be read', () async {
      final app = TestApp();
      await app.storeSession(AccountFamily.store);
      app.api
        ..on('GET', '/store/v1/me', (_) => FakeReply.unreachable())
        ..reply('POST', exchangeRoute, exchanged({'next': 'passkey'}));
      await app.container.read(sessionControllerProvider.notifier).restore();
      expect(sessionOf(app), isA<SessionUnreachable>());
      expect((await submit(app)).failure, isA<InvalidResponseFailure>());
    });

    test('refuses a spent link, or a link while another account is signed in, without ending that session', () async {
      for (final (status, code) in [(410, 'TOKEN_INVALID'), (409, 'CONFLICT')]) {
        final app = TestApp();
        await app.signIn(AccountFamily.store);
        app.api.problem('POST', exchangeRoute, status, code);
        expect(((await submit(app)).failure! as ApiFailure).status, status);
        expect(sessionOf(app), isA<SignedIn>());
      }
    });

    test('forgets the result on a sign-out', () async {
      final app = await visitorApp();
      opensSession(app, exchangeRoute, AccountFamily.store, body: exchanged());
      readsAccount(app, AccountFamily.store);
      await submit(app);
      await signOut(app);
      expect(app.container.read(linkSignInProvider), isA<ActionIdle<LinkExchange>>());
    });

    test('forgets a failure once nobody watches, so the next link starts clean', () async {
      final app = await visitorApp();
      app.api.problem('POST', exchangeRoute, 410, 'TOKEN_INVALID');
      final screen = app.container.listen(linkSignInProvider, (_, _) {});
      await app.container.read(linkSignInProvider.notifier).submit('link-token');
      expect(screen.read(), isA<ActionFailed<LinkExchange>>());
      screen.close();
      await app.container.pump();
      expect(app.container.read(linkSignInProvider), isA<ActionIdle<LinkExchange>>());
    });

    test('keeps the result of a screen that went away mid-way, until it is reset', () async {
      final app = await visitorApp();
      final answer = holds(app, exchangeRoute);
      readsAccount(app, AccountFamily.store);
      final screen = app.container.listen(linkSignInProvider, (_, _) {});
      final controller = app.container.read(linkSignInProvider.notifier);
      final running = controller.submit('link-token');
      await controller.submit('link-token');
      await pumpEventQueue();
      screen.close();
      await app.container.pump();
      await app.storeSession(AccountFamily.store);
      answer.complete(FakeReply(200, exchanged()));
      await running;
      await app.container.pump();
      expect(app.container.read(linkSignInProvider), isA<ActionDone<LinkExchange>>());
      app.container.read(linkSignInProvider.notifier).reset();
      await app.container.pump();
      expect(app.container.read(linkSignInProvider.notifier), isNot(same(controller)));
    });

    test('has nothing left to confirm once the sign-up is finished, here or elsewhere', () async {
      for (final conflict in [false, true]) {
        final app = await visitorApp();
        app.api.example('GET', '/store/v1/config');
        opensSession(
          app,
          exchangeRoute,
          AccountFamily.store,
          body: exchanged({'claimedOrders': 2, 'passwordSet': false, 'pendingDetails': pendingDetails}),
        );
        readsAccount(app, AccountFamily.store, {'hasPassword': false});
        final done = await submit(app) as ActionDone<LinkExchange>;

        if (conflict) {
          app.api.problem('POST', finishRoute, 409, 'CONFLICT');
        } else {
          app.api.reply('POST', finishRoute, accountOf(AccountFamily.store));
        }
        readsAccount(app, AccountFamily.store);
        app.watch(finishSignUpProvider);
        await app.container.read(finishSignUpProvider.notifier).submit(done.value.unfinished!, password);

        final left = (app.container.read(linkSignInProvider) as ActionDone<LinkExchange>).value;
        expect(left.unfinished, isNull, reason: 'conflict: $conflict');
        expect(left.claimedOrders, 2);
      }
    });

    test('keeps the answer when the account cannot be read right after it', () async {
      final unread = <String, ReplyWith>{
        'no network': (_) => FakeReply.unreachable(),
        'a server error': (_) => problemReply(500, 'INTERNAL_ERROR'),
      };
      for (final MapEntry(key: reason, value: answer) in unread.entries) {
        final app = await visitorApp();
        app.api
          ..example('GET', '/store/v1/config')
          ..on('GET', '/store/v1/me', answer);
        opensSession(
          app,
          exchangeRoute,
          AccountFamily.store,
          body: exchanged({'claimedOrders': 2, 'passwordSet': false, 'pendingDetails': pendingDetails}),
        );
        final state = await submit(app);
        expect(state, isA<ActionDone<LinkExchange>>(), reason: reason);
        final done = (state as ActionDone<LinkExchange>).value;
        expect(done.claimedOrders, 2, reason: reason);
        expect(done.unfinished?.firstName, 'Sam', reason: reason);
        expect(sessionOf(app), isA<SessionUnreachable>(), reason: reason);

        readsAccount(app, AccountFamily.store, {'hasPassword': false});
        await app.container.read(sessionControllerProvider.notifier).restore();
        expect(sessionOf(app), isA<SignedIn>(), reason: reason);
        expect(app.container.read(linkSignInProvider), same(state), reason: reason);
      }
    });

    test('fails when the session is over before the account is read', () async {
      final app = await visitorApp();
      app.api.problem('GET', '/store/v1/me', 401, 'UNAUTHORIZED');
      opensSession(app, exchangeRoute, AccountFamily.store, body: exchanged());
      expect(await submit(app), isNot(isA<ActionDone<LinkExchange>>()));
      expect(sessionOf(app), isA<SignedOut>());
    });

    test('fails when the session is over before the app has found the one it had', () async {
      final app = TestApp();
      await app.storeSession(AccountFamily.store);
      app.api
        ..on('GET', '/store/v1/me', (_) => Completer<FakeReply>().future)
        ..problem('GET', '/store/v1/me', 401, 'UNAUTHORIZED');
      app.watch(sessionControllerProvider);
      await pumpEventQueue();
      expect(sessionOf(app), isA<SessionRestoring>());
      opensSession(app, exchangeRoute, AccountFamily.store, body: exchanged());
      expect((await submit(app)).failure, isA<ApiFailure>());
      expect(sessionOf(app), isA<SignedOut>());
    });

    test('is dropped by a sign-out while it runs', () async {
      final app = TestApp();
      await app.signIn(AccountFamily.store);
      final answer = holds(app, exchangeRoute);
      final running = submit(app);
      await pumpEventQueue();
      await signOut(app);
      answer.complete(FakeReply(200, exchanged()));
      expect(await running, isA<ActionIdle<LinkExchange>>());
      expect(sessionOf(app), isA<SignedOut>());
    });

    test('leaves the next exchange alone when one that a sign-out dropped ends late', () async {
      final app = TestApp();
      await app.signIn(AccountFamily.store);
      final lateAccount = Completer<FakeReply>();
      final secondAnswer = Completer<FakeReply>();
      app.api.reply('POST', exchangeRoute, exchanged());
      app.api.on('POST', exchangeRoute, (_) => secondAnswer.future);
      app.api.on('GET', '/store/v1/me', (_) => lateAccount.future);

      final screen = app.container.listen(linkSignInProvider, (_, _) {});
      final first = app.container.read(linkSignInProvider.notifier).submit('first-link');
      await pumpEventQueue();
      await signOut(app);
      final second = app.container.read(linkSignInProvider.notifier).submit('next-link');
      await pumpEventQueue();
      lateAccount.complete(FakeReply(200, accountOf(AccountFamily.store)));
      await first;

      expect(screen.read(), isA<ActionRunning<LinkExchange>>());
      await app.container.read(linkSignInProvider.notifier).submit('next-link');
      // Its result still waits for whoever comes back to it.
      screen.close();
      await app.container.pump();
      readsAccount(app, AccountFamily.store);
      await app.storeSession(AccountFamily.store);
      secondAnswer.complete(FakeReply(200, exchanged({'claimedOrders': 1})));
      await second;
      await app.container.pump();

      expect((app.container.read(linkSignInProvider) as ActionDone<LinkExchange>).value.claimedOrders, 1);
      expect(app.api.sent('POST', exchangeRoute).map((r) => (r.body! as Map)['token']), ['first-link', 'next-link']);
    });

    test('spends the link once on a double tap', () async {
      final app = await visitorApp();
      opensSession(app, exchangeRoute, AccountFamily.store, body: exchanged());
      readsAccount(app, AccountFamily.store);
      await Future.wait([submit(app), submit(app)]);
      expect(app.api.sent('POST', exchangeRoute), hasLength(1));
    });
  });

  group('setting a password by link', () {
    Future<ActionState<void>> submit(TestApp app, {String second = password}) async {
      app.watch(setPasswordProvider);
      await app.container.read(setPasswordProvider.notifier).submit('link-token', password, second);
      return app.container.read(setPasswordProvider);
    }

    test('sends the token and the password, and signs nobody in', () async {
      final app = await visitorApp();
      app.api.reply('POST', resetRoute, null);
      expect(await submit(app), isA<ActionDone<void>>());
      expect(app.api.requests.single.body, {'token': 'link-token', 'password': password});
      expect(sessionOf(app), isA<SignedOut>());
    });

    test('sends nothing while the boxes differ', () async {
      final app = await visitorApp();
      final failure = (await submit(app, second: 'other')).failure! as ValidationFailure;
      expect(failure.fields.single.code, 'passwords_differ');
      expect(app.api.requests, isEmpty);
    });

    test('lands on signed out when it ended the session of this app', () async {
      for (final family in AccountFamily.values) {
        final app = TestApp();
        await app.signIn(family);
        app.api.reply('POST', resetRoute, null);
        app.api.problem('GET', accountRoute(family), 401, 'UNAUTHORIZED');
        expect(await submit(app), isA<ActionDone<void>>());
        expect(sessionOf(app), isA<SignedOut>());
      }
    });

    test('leaves the session of another account', () async {
      final app = TestApp();
      await app.signIn(AccountFamily.client);
      app.api.reply('POST', resetRoute, null);
      await submit(app);
      expect(sessionOf(app), isA<SignedIn>());
    });

    test('keeps the session when the link or the password is refused', () async {
      for (final (status, code) in [(410, 'TOKEN_INVALID'), (422, 'WEAK_PASSWORD')]) {
        final app = TestApp();
        await app.signIn(AccountFamily.store);
        app.api.problem('POST', resetRoute, status, code);
        expect(((await submit(app)).failure! as ApiFailure).code, code);
        expect(sessionOf(app), isA<SignedIn>());
        expect(app.api.sent('GET', '/store/v1/me'), hasLength(1));
      }
    });
  });

  group('verifying an address', () {
    Future<ActionState<void>> submit(TestApp app) async {
      app.watch(verifyEmailProvider);
      await app.container.read(verifyEmailProvider.notifier).submit('link-token');
      return app.container.read(verifyEmailProvider);
    }

    test('sends the token only when asked to', () async {
      final app = await visitorApp();
      app.api.reply('POST', verifyRoute, null);
      app.watch(verifyEmailProvider);
      await pumpEventQueue();
      expect(app.api.requests, isEmpty);
      expect(await submit(app), isA<ActionDone<void>>());
      expect(app.api.requests.single.body, {'token': 'link-token'});
    });

    test('reads the account again when the app is signed in', () async {
      final app = TestApp();
      await app.signIn(AccountFamily.client);
      app.api.reply('POST', verifyRoute, null);
      readsAccount(app, AccountFamily.client, {'emailVerifiedAt': '2026-12-01T10:00:00.000Z'});
      await submit(app);
      expect((sessionOf(app) as SignedIn).account.isEmailVerified, isTrue);
    });

    test('keeps the session when the link is spent', () async {
      final app = TestApp();
      await app.signIn(AccountFamily.store);
      app.api.problem('POST', verifyRoute, 410, 'TOKEN_INVALID');
      expect(((await submit(app)).failure! as ApiFailure).status, 410);
      expect(sessionOf(app), isA<SignedIn>());
    });
  });

  group('sending the verification email again', () {
    Future<ActionState<VerificationMail>> submit(TestApp app) async {
      app.watch(resendVerificationProvider);
      await app.container.read(resendVerificationProvider.notifier).submit();
      return app.container.read(resendVerificationProvider);
    }

    Future<TestApp> merchant() async {
      final app = TestApp();
      await app.signIn(AccountFamily.client);
      return app;
    }

    test('is offered only to a merchant whose address is not verified', () async {
      final app = await merchant();
      expect(app.container.read(verificationResendOfferedProvider), isTrue);
      final verified = TestApp();
      await verified.signIn(AccountFamily.client, account: {'emailVerifiedAt': '2026-12-01T10:00:00.000Z'});
      expect(verified.container.read(verificationResendOfferedProvider), isFalse);
      final retail = TestApp();
      await retail.signIn(AccountFamily.store, account: {'emailVerifiedAt': null});
      expect(retail.container.read(verificationResendOfferedProvider), isFalse);
      expect((await visitorApp()).container.read(verificationResendOfferedProvider), isFalse);
    });

    test('says that it was sent', () async {
      final app = await merchant();
      app.api.reply('POST', resendRoute, null);
      expect((await submit(app) as ActionDone<VerificationMail>).value, VerificationMail.sent);
    });

    test('takes a 409 as verified and reads the account again', () async {
      final app = await merchant();
      app.api.problem('POST', resendRoute, 409, 'CONFLICT');
      readsAccount(app, AccountFamily.client, {'emailVerifiedAt': '2026-12-01T10:00:00.000Z'});
      expect((await submit(app) as ActionDone<VerificationMail>).value, VerificationMail.alreadyVerified);
      expect(app.container.read(verificationResendOfferedProvider), isFalse);
    });

    test('keeps the wait of a rate limit', () async {
      final app = await merchant();
      app.api.problem('POST', resendRoute, 429, 'RATE_LIMITED', headers: {'retry-after': '1800'});
      expect(((await submit(app)).failure! as ApiFailure).retryAfter, const Duration(minutes: 30));
    });

    test('lands on signed out when the session is over', () async {
      final app = await merchant();
      app.api.problem('POST', resendRoute, 401, 'UNAUTHORIZED');
      await submit(app);
      expect(sessionOf(app), isA<SignedOut>());
    });

    test('is dropped by a sign-out while it runs', () async {
      final app = await merchant();
      final answer = holds(app, resendRoute);
      final running = submit(app);
      await pumpEventQueue();
      await signOut(app);
      answer.complete(FakeReply(204, null));
      expect(await running, isA<ActionIdle<VerificationMail>>());
    });

    test('sends once on a double tap', () async {
      final app = await merchant();
      app.api.reply('POST', resendRoute, null);
      await Future.wait([submit(app), submit(app)]);
      expect(app.api.sent('POST', resendRoute), hasLength(1));
    });
  });
}

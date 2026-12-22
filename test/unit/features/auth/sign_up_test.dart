import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/domain/person_details.dart';
import 'package:imei_hub/features/auth/domain/sign_in.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'auth_support.dart';

const signUpRoute = '/store/v1/auth/sign-up';
const finishRoute = '/store/v1/auth/sign-up/finish';
const password = ' Orchard-Lantern-8841 ';

const typed = PersonDetails(
  firstName: '\u200fSam\u200e ',
  lastName: ' Hamdan',
  country: 'GB',
  phone: ' +44 (20) 7946-0000 ',
);
const cleaned = {'firstName': 'Sam', 'lastName': 'Hamdan', 'country': 'GB', 'phone': '+442079460000'};

/// The settings of the shop sell to GB only.
void shop(TestApp app) => app.api.example('GET', '/store/v1/config');

List<String> wrongBoxes(Failure? failure) => [
  for (final field in switch (failure) {
    ValidationFailure(:final fields) => fields,
    ApiFailure(:final fields) => fields,
    _ => const <FieldFailure>[],
  })
    '${field.field}:${field.code}',
];

void main() {
  group('sign-up', () {
    Future<TestApp> visitor() async {
      final app = await visitorApp();
      shop(app);
      return app;
    }

    Future<ActionState<String>> submit(
      TestApp app, {
      PersonDetails details = typed,
      String email = ' sam@example.com ',
      String secret = password,
    }) async {
      app.watch(signUpProvider);
      await app.container.read(signUpProvider.notifier).submit(details, email: email, password: secret);
      return app.container.read(signUpProvider);
    }

    test('sends the cleaned details and the password as typed, and keeps only the address', () async {
      final app = await visitor();
      app.api.reply('POST', signUpRoute, null);
      expect((await submit(app) as ActionDone<String>).value, 'sam@example.com');
      final request = app.api.sent('POST', signUpRoute).single;
      expect(request.body, {'email': 'sam@example.com', 'password': password, ...cleaned});
      expect(request.headers['x-turnstile-token'], 'token-1');
      expect(sessionOf(app), isA<SignedOut>());
    });

    test('sends nothing while boxes are wrong, and lists them in order', () async {
      final app = await visitor();
      final state = await submit(
        app,
        details: const PersonDetails(country: 'FR'),
        email: 'sam',
        secret: 'short',
      );
      expect(wrongBoxes(state.failure), [
        'firstName:required',
        'lastName:required',
        'email:email_shape',
        'country:country_choice',
        'phone:required',
        'password:password_length',
      ]);
      expect(app.api.sent('POST', signUpRoute), isEmpty);
      expect(app.human.asked, 0);
    });

    test('words the refusal of the server like its own checks', () async {
      final app = await visitor();
      app.api.problem(
        'POST',
        signUpRoute,
        422,
        'VALIDATION_FAILED',
        errors: [(field: 'country', code: 'unsupported'), (field: 'firstName', code: 'invalid_format')],
      );
      expect(wrongBoxes((await submit(app)).failure), ['firstName:name_length', 'country:country_choice']);
    });

    test('keeps the code of a password the policy refuses, which has its own sentence', () async {
      final app = await visitor();
      app.api.problem('POST', signUpRoute, 422, 'WEAK_PASSWORD', errors: [(field: 'password', code: 'WEAK_PASSWORD')]);
      expect(wrongBoxes((await submit(app)).failure), ['password:WEAK_PASSWORD']);
    });

    test('keeps the wait of a rate limit', () async {
      final app = await visitor();
      app.api.problem('POST', signUpRoute, 429, 'RATE_LIMITED', headers: {'retry-after': '600'});
      expect(((await submit(app)).failure! as ApiFailure).retryAfter, const Duration(minutes: 10));
    });

    test('sends nothing without the human check', () async {
      final app = await visitor();
      app.human.failure = const HumanCheckFailure();
      expect((await submit(app)).failure, isA<HumanCheckFailure>());
      expect(app.api.sent('POST', signUpRoute), isEmpty);
    });

    test('sends once on a double tap', () async {
      final app = await visitor();
      app.api.reply('POST', signUpRoute, null);
      await Future.wait([submit(app), submit(app)]);
      expect(app.api.sent('POST', signUpRoute), hasLength(1));
    });
  });

  group('finishing a sign-up', () {
    const account = {'hasPassword': false, 'name': ''};

    Future<TestApp> unfinished() async {
      final app = TestApp();
      await app.signIn(AccountFamily.store, account: account);
      shop(app);
      return app;
    }

    Future<ActionState<SignUpFinish>> submit(TestApp app, {PersonDetails details = typed}) async {
      app.watch(finishSignUpProvider);
      await app.container.read(finishSignUpProvider.notifier).submit(details, password);
      return app.container.read(finishSignUpProvider);
    }

    test('sends the details without an address and reads the account again', () async {
      final app = await unfinished();
      app.api.reply('POST', finishRoute, accountOf(AccountFamily.store));
      readsAccount(app, AccountFamily.store);
      expect((await submit(app) as ActionDone<SignUpFinish>).value, SignUpFinish.finished);
      expect(app.api.sent('POST', finishRoute).single.body, {'password': password, ...cleaned});
      expect((sessionOf(app) as SignedIn).account.hasPassword, isTrue);
    });

    test('sends nothing while boxes are wrong', () async {
      final app = await unfinished();
      final state = await submit(app, details: typed.copyWith(lastName: ''));
      expect(wrongBoxes(state.failure), ['lastName:required']);
      expect(app.api.sent('POST', finishRoute), isEmpty);
    });

    test('words the refusal of the server like its own checks', () async {
      final app = await unfinished();
      app.api.problem(
        'POST',
        finishRoute,
        422,
        'VALIDATION_FAILED',
        errors: [(field: 'phone', code: 'invalid_format')],
      );
      expect(wrongBoxes((await submit(app)).failure), ['phone:phone_shape']);
    });

    test('says that it was finished already when a 409 finds that the account has a password', () async {
      final app = await unfinished();
      app.api.problem('POST', finishRoute, 409, 'CONFLICT');
      readsAccount(app, AccountFamily.store);
      expect((await submit(app) as ActionDone<SignUpFinish>).value, SignUpFinish.alreadyFinished);
    });

    test('says the same when the answer to the first press was lost and the server had saved it', () async {
      final app = await unfinished();
      app.api
        ..on('POST', finishRoute, (_) => FakeReply.unreachable())
        ..problem('POST', finishRoute, 409, 'CONFLICT');
      expect((await submit(app)).failure, isA<NetworkFailure>());
      readsAccount(app, AccountFamily.store);
      expect((await submit(app) as ActionDone<SignUpFinish>).value, SignUpFinish.alreadyFinished);
    });

    test('asks for a new link when a 409 leaves the account without a password', () async {
      final app = await unfinished();
      app.api.problem('POST', finishRoute, 409, 'CONFLICT');
      final failure = (await submit(app)).failure! as ApiFailure;
      expect(failure.code, signUpTooOldCode);
      expect(failureText(failure), 'Ask for a new sign-in link, open it and finish within an hour.');
      expect(app.api.sent('GET', '/store/v1/me'), hasLength(2));
      expect(sessionOf(app), isA<SignedIn>());
    });

    test('keeps the 409 as it is when the account cannot be read', () async {
      final app = await unfinished();
      app.api.problem('POST', finishRoute, 409, 'CONFLICT');
      app.api.problem('GET', '/store/v1/me', 500, 'INTERNAL_ERROR');
      expect(((await submit(app)).failure! as ApiFailure).code, ApiCodes.conflict);
      expect(sessionOf(app), isA<SignedIn>());
    });

    test('lands on signed out when the session is over', () async {
      final app = await unfinished();
      app.api.problem('POST', finishRoute, 401, 'UNAUTHORIZED');
      await submit(app);
      expect(sessionOf(app), isA<SignedOut>());
    });

    test('is dropped by a sign-out while it runs', () async {
      final app = await unfinished();
      final answer = holds(app, finishRoute);
      final running = submit(app);
      await pumpEventQueue();
      await signOut(app);
      answer.complete(FakeReply(200, accountOf(AccountFamily.store)));
      expect(await running, isA<ActionIdle<void>>());
      expect(sessionOf(app), isA<SignedOut>());
    });

    test('sends once on a double tap', () async {
      final app = await unfinished();
      app.api.reply('POST', finishRoute, accountOf(AccountFamily.store));
      readsAccount(app, AccountFamily.store);
      await Future.wait([submit(app), submit(app)]);
      expect(app.api.sent('POST', finishRoute), hasLength(1));
    });
  });
}

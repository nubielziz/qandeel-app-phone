import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/account/application/security_controllers.dart';
import 'package:imei_hub/features/account/domain/security.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'account_samples.dart';

/// The routes of each family: password, then the three of two-step sign-in, then the account's own.
const _routes = {
  AccountFamily.store: (
    password: '/store/v1/me/password',
    setup: '/store/v1/me/2fa/setup',
    enable: '/store/v1/me/2fa/enable',
    disable: '/store/v1/me/2fa/disable',
    me: '/store/v1/me',
  ),
  AccountFamily.client: (
    password: '/client/security/password',
    setup: '/client/security/2fa/setup',
    enable: '/client/security/2fa/enable',
    disable: '/client/security/2fa/disable',
    me: '/client/auth/me',
  ),
};

const _logout = '/client/auth/logout';

void main() {
  late TestApp app;
  setUp(() => app = TestApp());

  bool? twoStepOn() => app.container.read(accountProvider)?.twoFactorEnabled;
  TwoFactorState twoStep() => app.container.read(twoFactorProvider);
  TwoFactorController controller() => app.container.read(twoFactorProvider.notifier);

  Future<void> signIn(AccountFamily family, [Map<String, Object?> account = const {}]) async {
    await app.signIn(family, account: account);
    app.watch(twoFactorProvider);
    app.watch(passwordChangeProvider);
  }

  /// What the account route answers from now on.
  void accountIs(AccountFamily family, Map<String, Object?> account) =>
      app.api.reply('GET', _routes[family]!.me, me(family, account));

  group('the password', () {
    Future<ActionState<void>> change({
      String current = 'Orchard-Lantern-8841',
      String next = 'Quartz-Meadow-9082',
      String? confirmation,
    }) async {
      await app.container
          .read(passwordChangeProvider.notifier)
          .change(current: current, next: next, confirmation: confirmation ?? next);
      return app.container.read(passwordChangeProvider);
    }

    for (final MapEntry(key: family, value: routes) in _routes.entries) {
      test('is changed on the route of the ${family.name} family, and the account is read again', () async {
        await signIn(family);
        app.api.reply('POST', routes.password, null);
        final reads = app.api.sent('GET', routes.me).length;
        expect(await change(), isA<ActionDone<void>>());
        expect(app.api.sent('POST', routes.password).single.body, {
          'currentPassword': 'Orchard-Lantern-8841',
          'newPassword': 'Quartz-Meadow-9082',
        });
        expect(app.api.sent('GET', routes.me), hasLength(reads + 1));
      });
    }

    test('needs both passwords and two equal new boxes before anything is sent', () async {
      await signIn(AccountFamily.store);
      final empty = await change(current: '', next: '');
      expect((empty.failure! as ValidationFailure).fields, [
        const FieldFailure(field: 'currentPassword', code: 'required'),
        const FieldFailure(field: 'newPassword', code: 'required'),
      ]);
      final different = await change(confirmation: 'other');
      expect((different.failure! as ValidationFailure).fields, [
        const FieldFailure(field: 'confirm', code: 'passwords_differ'),
      ]);
      expect(app.api.sent('POST', '/store/v1/me/password'), isEmpty);
    });

    test('a wrong current password keeps the person signed in', () async {
      await signIn(AccountFamily.store);
      app.api.problem(
        'POST',
        '/store/v1/me/password',
        422,
        'VALIDATION_FAILED',
        errors: [(field: 'currentPassword', code: 'INVALID_PASSWORD')],
      );
      final failure = (await change()).failure! as ApiFailure;
      expect(fieldText(failure.field('currentPassword')!), 'The current password is not correct.');
      expect(app.container.read(accountProvider), isNotNull);
    });

    test('an account that turns out to have none is read again and told so', () async {
      await signIn(AccountFamily.client);
      app.api.problem('POST', '/client/security/password', 409, 'CONFLICT');
      accountIs(AccountFamily.client, {'hasPassword': false});
      final state = await change();
      expect(state.failure?.code, 'PASSWORD_NOT_SET');
      expect(app.container.read(accountProvider)?.hasPassword, isFalse);
    });

    test('that replaces a temporary one is known to be changed also when the answer was lost', () async {
      await signIn(AccountFamily.client, {'mustChangePassword': true});
      app.api.on('POST', '/client/security/password', (_) => FakeReply.unreachable());
      accountIs(AccountFamily.client, {'mustChangePassword': false});
      expect(await change(), isA<ActionDone<void>>());

      accountIs(AccountFamily.client, {'mustChangePassword': true});
      await app.container.read(sessionControllerProvider.notifier).reloadAccount();
      expect((await change()).failure, isA<NetworkFailure>());
      expect(app.api.sent('POST', '/client/security/password'), hasLength(2), reason: 'a write is never repeated');
    });

    test('of any other account may have been changed when the answer was lost, and nothing says so', () async {
      await signIn(AccountFamily.store);
      app.api.on('POST', '/store/v1/me/password', (_) => FakeReply.unreachable());
      final failure = (await change()).failure;
      expect(failure, isA<NetworkFailure>());
      expect(failure!.isOutcomeUnknown, isTrue);
    });
  });

  group('two-step sign-in', () {
    for (final MapEntry(key: family, value: routes) in _routes.entries) {
      test('is set up, confirmed and turned off on the routes of the ${family.name} family', () async {
        await signIn(family);
        app.api
          ..example('POST', routes.setup)
          ..reply('POST', routes.enable, null)
          ..reply('POST', routes.disable, null);

        await controller().setUp();
        expect(twoStep().setup?.secret, startsWith('JBSWY3DP'));
        expect(twoStep().setup.toString(), isNot(contains('JBSWY3DP')));
        expect(twoStepOn(), isFalse);

        accountIs(family, {'twofaEnabled': true});
        await controller().enable(' ١٢٣ 456 ');
        expect(app.api.sent('POST', routes.enable).single.body, {'code': '123456'});
        expect(twoStep().setup, isNull);
        expect(twoStep().action, isA<ActionDone<bool>>().having((done) => done.value, 'on', isTrue));
        expect(twoStepOn(), isTrue);

        accountIs(family, {'twofaEnabled': false});
        await controller().disable('654321');
        expect(app.api.sent('POST', routes.disable).single.body, {'code': '654321'});
        expect(twoStep().action, isA<ActionDone<bool>>().having((done) => done.value, 'on', isFalse));
        expect(twoStepOn(), isFalse);
      });
    }

    test('shows the new state even when the account cannot be read again', () async {
      await signIn(AccountFamily.store);
      app.api
        ..reply('POST', '/store/v1/me/2fa/enable', null)
        ..problem('GET', '/store/v1/me', 500, 'INTERNAL_ERROR');
      await controller().enable('123456');
      expect(twoStepOn(), isTrue);
    });

    test('is known to be on or off when the answer was lost and the account can be read', () async {
      await signIn(AccountFamily.store);
      app.api
        ..example('POST', '/store/v1/me/2fa/setup')
        ..on('POST', '/store/v1/me/2fa/enable', (_) => FakeReply.unreachable())
        ..on('POST', '/store/v1/me/2fa/disable', (_) => FakeReply(502, ''));
      await controller().setUp();
      await controller().enable('123456');
      expect(twoStep().action.failure, isA<NetworkFailure>());
      expect(twoStep().setup, isNotNull, reason: 'the account says it is still off');

      accountIs(AccountFamily.store, {'twofaEnabled': true});
      await controller().enable('123456');
      expect(twoStep().action, isA<ActionDone<bool>>().having((done) => done.value, 'on', isTrue));
      expect(twoStep().setup, isNull);
      expect(twoStepOn(), isTrue);

      accountIs(AccountFamily.store, {'twofaEnabled': false});
      await controller().disable('123456');
      expect(twoStep().action, isA<ActionDone<bool>>().having((done) => done.value, 'on', isFalse));
      expect(twoStepOn(), isFalse);
    });

    test('a code that is not six digits is not sent, and the secret stays', () async {
      await signIn(AccountFamily.store);
      app.api.example('POST', '/store/v1/me/2fa/setup');
      await controller().setUp();
      await controller().enable('12345');
      expect((twoStep().action.failure! as ValidationFailure).fields, [
        const FieldFailure(field: 'code', code: 'code_shape'),
      ]);
      expect(twoStep().setup, isNotNull);
      expect(app.api.sent('POST', '/store/v1/me/2fa/enable'), isEmpty);
    });

    test('a refused code keeps the secret and has one sentence', () async {
      await signIn(AccountFamily.store);
      app.api
        ..example('POST', '/store/v1/me/2fa/setup')
        ..problem(
          'POST',
          '/store/v1/me/2fa/enable',
          422,
          'VALIDATION_FAILED',
          errors: [(field: 'code', code: 'INVALID_CODE')],
        );
      await controller().setUp();
      await controller().enable('000000');
      final failure = twoStep().action.failure! as ApiFailure;
      expect(fieldText(failure.field('code')!), 'That code is not correct. Try the newest code.');
      expect(twoStep().setup, isNotNull);
    });

    test('cancel forgets the secret', () async {
      await signIn(AccountFamily.store);
      app.api.example('POST', '/store/v1/me/2fa/setup');
      await controller().setUp();
      controller().cancel();
      expect(twoStep().setup, isNull);
      expect(twoStep().action, isA<ActionIdle<bool>>());
    });

    test('a secret that arrives after cancel is dropped', () async {
      await signIn(AccountFamily.store);
      final slow = Completer<FakeReply>();
      app.api.on('POST', '/store/v1/me/2fa/setup', (_) => slow.future);
      final asking = controller().setUp();
      await controller().setUp();
      await pumpEventQueue();
      expect(app.api.sent('POST', '/store/v1/me/2fa/setup'), hasLength(1));
      controller().cancel();
      slow.complete(FakeReply(200, {'secret': 's', 'otpauthUrl': 'otpauth://totp/x', 'qrSvg': '<svg/>'}));
      await asking;
      expect(twoStep().setup, isNull);
    });

    for (final (code, on) in [('TWOFA_ALREADY_ENABLED', true), ('TWOFA_NOT_ENABLED', false)]) {
      test('follows the server on $code and reads the account again', () async {
        await signIn(AccountFamily.client, {'twofaEnabled': !on});
        app.api.problem('POST', '/client/security/2fa/disable', 409, code);
        accountIs(AccountFamily.client, {'twofaEnabled': on});
        final reads = app.api.sent('GET', '/client/auth/me').length;
        await controller().disable('123456');
        expect(twoStepOn(), on);
        expect(twoStep().action.failure?.code, code);
        expect(twoStep().setup, isNull);
        expect(app.api.sent('GET', '/client/auth/me'), hasLength(reads + 1));
      });
    }

    test('says what is missing when the API refuses to set it up', () async {
      await signIn(AccountFamily.store);
      app.api.problem('POST', '/store/v1/me/2fa/setup', 409, 'CONFLICT');
      await controller().setUp();
      expect(twoStep().action.failure?.code, 'TWOFA_UNAVAILABLE');
      expect(twoStep().setup, isNull);
    });

    test('is not offered to an account without a password', () async {
      await signIn(AccountFamily.store, {'hasPassword': false});
      await controller().setUp();
      expect(app.api.sent('POST', '/store/v1/me/2fa/setup'), isEmpty);
    });

    test('nothing of a setup stays after a sign-out, and a late answer does not bring it back', () async {
      await signIn(AccountFamily.store);
      final slow = Completer<FakeReply>();
      app.api
        ..on('POST', '/store/v1/me/2fa/setup', (_) => slow.future)
        ..reply('POST', _logout, null);
      final asking = controller().setUp();
      await pumpEventQueue();
      await app.container.read(sessionControllerProvider.notifier).signOut();
      await pumpEventQueue();
      slow.complete(FakeReply(200, {'secret': 's', 'otpauthUrl': 'otpauth://totp/x', 'qrSvg': '<svg/>'}));
      await asking;
      expect(twoStep().setup, isNull);
      expect(twoStep().action, isA<ActionIdle<bool>>());
    });

    test('a late confirmation does not touch the next account', () async {
      await signIn(AccountFamily.store);
      final slow = Completer<FakeReply>();
      app.api.on('POST', '/store/v1/me/2fa/enable', (_) => slow.future);
      final confirming = controller().enable('123456');
      await pumpEventQueue();
      await app.signIn(AccountFamily.store, account: {'id': 99});
      await pumpEventQueue();
      slow.complete(FakeReply(204, null));
      await confirming;
      expect(twoStepOn(), isFalse);
      expect(twoStep().action, isA<ActionIdle<bool>>());
    });
  });

  group('a late answer of an account that signed out', () {
    Future<void> password(ProviderContainer container) => container
        .read(passwordChangeProvider.notifier)
        .change(current: 'Orchard-Lantern-8841', next: 'Quartz-Meadow-9082', confirmation: 'Quartz-Meadow-9082');
    Future<void> enable(ProviderContainer container) => container.read(twoFactorProvider.notifier).enable('123456');

    final calls = [
      (name: 'a changed password', path: '/store/v1/me/password', status: 204, code: '', call: password),
      (name: 'a missing password', path: '/store/v1/me/password', status: 409, code: 'CONFLICT', call: password),
      (name: 'two-step turned on', path: '/store/v1/me/2fa/enable', status: 204, code: '', call: enable),
      (name: 'two-step refused', path: '/store/v1/me/2fa/enable', status: 409, code: 'CONFLICT', call: enable),
    ];
    for (final (:name, :path, :status, :code, :call) in calls) {
      test('with $name leaves the next sign-in waiting for its code', () async {
        await signIn(AccountFamily.store);
        final slow = Completer<FakeReply>();
        app.api
          ..on('POST', path, (_) => slow.future)
          ..reply('POST', _logout, null);
        final running = call(app.container);
        await pumpEventQueue();
        final session = app.container.read(sessionControllerProvider.notifier);
        await session.signOut();
        session.pending(SignInStep.code);
        // The waiting sign-in has its cookies already, and may not read an account yet.
        await app.storeSession(AccountFamily.store);
        app.api.problem('GET', '/store/v1/me', 401, 'UNAUTHORIZED');
        final reads = app.api.sent('GET', '/store/v1/me').length;
        slow.complete(status == 204 ? FakeReply(status, null) : problemReply(status, code));
        await running;
        await pumpEventQueue();
        expect(app.container.read(sessionControllerProvider), isA<SignInPending>());
        expect(app.api.sent('GET', '/store/v1/me'), hasLength(reads));
        expect(await app.container.read(sessionCookiesProvider).family(), AccountFamily.store);
      });
    }

    test('is not the same as a screen that was only closed: the account is still read again', () async {
      await app.signIn(AccountFamily.store);
      final screen = app.container.listen(passwordChangeProvider, (_, _) {});
      final slow = Completer<FakeReply>();
      app.api.on('POST', '/store/v1/me/password', (_) => slow.future);
      final reads = app.api.sent('GET', '/store/v1/me').length;
      final changing = password(app.container);
      await pumpEventQueue();
      screen.close();
      await pumpEventQueue();
      slow.complete(FakeReply(204, null));
      await changing;
      expect(app.api.sent('GET', '/store/v1/me'), hasLength(reads + 1));
    });
  });

  test('a code is read with Latin digits and without spaces', () {
    expect(normalizeCode(' 12۳ 456\n'), '123456');
    expect(checkCode('123456'), isNull);
    expect(checkCode('12345a'), isNotNull);
  });
}

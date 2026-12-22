import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/account/application/security_controllers.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/domain/link_exchange.dart';
import 'package:imei_hub/features/auth/domain/person_details.dart';
import 'package:imei_hub/features/auth/domain/sign_in.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';

import 'support/local_backend.dart';
import 'support/real_app.dart';

const _password = 'A-Longer-Passphrase-77';
const _details = PersonDetails(firstName: 'Nadia', lastName: 'Example', phone: '+4915112345678', country: 'DE');

void main() {
  late final backend = LocalBackend.instance;

  AccountProfile accountOf(RealApp app) => app.container.read(accountProvider)!;

  /// Fills in the sign-up form and gives the link that was mailed.
  Future<String> signUp(RealApp app, String email) async {
    await app.waitFor(sessionControllerProvider, (state) => state is SignedOut);
    app.watch(signUpProvider);
    await app.container.read(signUpProvider.notifier).submit(_details, email: email, password: _password);
    expect(app.container.read(signUpProvider).failure, isNull);
    return backend.mailedLink(email, path: '/sign-in');
  }

  Future<ActionState<LinkExchange>> openLink(RealApp app, String link) async {
    await app.waitFor(sessionControllerProvider, (state) => state is! SessionRestoring);
    app.watch(linkSignInProvider);
    await app.container.read(linkSignInProvider.notifier).submit(app.pasted<SignInLinkDestination>(link).token);
    return app.container.read(linkSignInProvider);
  }

  group('against the local backend', skip: LocalBackend.skip, () {
    test('signs up and opens the emailed link in the same app', () async {
      final app = RealApp();
      final email = LocalBackend.freshEmail('signup');
      final link = await signUp(app, email);
      final exchange = ((await openLink(app, link)) as ActionDone<LinkExchange>).value;
      expect((exchange.next, exchange.unfinished, exchange.openedFor), (SignInNext.done, null, null));
      final account = accountOf(app);
      expect((account.email, account.name, account.country), (email, 'Nadia Example', 'DE'));
      expect((account.hasPassword, account.isEmailVerified, account.family), (true, true, AccountFamily.store));

      app.container.read(linkSignInProvider.notifier).reset();
      final again = await openLink(RealApp(), link);
      expect((again.failure! as ApiFailure).code, ApiCodes.tokenInvalid);
    });

    test('opens a sign-up link on another device and finishes there', () async {
      final email = LocalBackend.freshEmail('elsewhere');
      final link = await signUp(RealApp(), email);
      final app = RealApp();
      final exchange = ((await openLink(app, link)) as ActionDone<LinkExchange>).value;
      expect(exchange.openedFor, isNotNull);
      expect(exchange.unfinished, _details);
      expect(accountOf(app).hasPassword, isFalse);

      app.watch(finishSignUpProvider);
      await app.container.read(finishSignUpProvider.notifier).submit(exchange.unfinished!, _password);
      expect(app.container.read(finishSignUpProvider), isA<ActionDone<SignUpFinish>>());
      expect((accountOf(app).name, accountOf(app).hasPassword), ('Nadia Example', true));
    });

    test('signs in with an emailed link, and with a password set by another one', () async {
      final account = await backend.newAccount();
      final app = RealApp();
      await app.waitFor(sessionControllerProvider, (state) => state is SignedOut);
      app.watch(signInLinkRequestProvider);
      await app.container.read(signInLinkRequestProvider.notifier).submit(account.email);
      await openLink(app, await backend.mailedLink(account.email, path: '/sign-in'));
      expect(accountOf(app).id, account.id);

      app.watch(passwordLinkRequestProvider);
      await app.container.read(passwordLinkRequestProvider.notifier).submit(account.email);
      final link = await backend.mailedLink(account.email, path: '/set-password');
      app.watch(setPasswordProvider);
      await app.container
          .read(setPasswordProvider.notifier)
          .submit(app.pasted<SetPasswordLinkDestination>(link).token, _password, _password);
      expect(app.container.read(setPasswordProvider).failure, isNull);
      // Every session of the account ended with it, this one too.
      expect(app.session, isA<SignedOut>());

      await app.submitPassword(account.email, account.password);
      expect((app.container.read(passwordSignInProvider).failure! as ApiFailure).code, wrongCredentialsCode);
      await app.submitPassword(account.email, _password);
      expect(app.session, isA<SignedIn>());
    });

    test('replaces a temporary password before it goes on', () async {
      final account = await backend.newAccount();
      final temporary = await backend.staff('temporaryPassword', [account.id]);
      final app = RealApp();
      await app.submitPassword(account.email, temporary! as String);
      expect((app.session as SignInPending).step, SignInStep.newPassword);
      app.watch(newPasswordProvider);
      await app.container.read(newPasswordProvider.notifier).submit(_password, _password);
      expect(app.container.read(newPasswordProvider).failure, isNull);
      expect(accountOf(app).mustChangePassword, isFalse);
    });

    for (final isMerchant in [false, true]) {
      final who = isMerchant ? 'a merchant' : 'a customer';
      test('$who turns the two-step sign-in on, signs in with a code and turns it off', () async {
        final account = await backend.newAccount(isMerchant: isMerchant);
        final app = RealApp();
        await app.signIn(account);
        app.watch(twoFactorProvider);
        final twoFactor = app.container.read(twoFactorProvider.notifier);
        await twoFactor.setUp();
        final secret = app.container.read(twoFactorProvider).setup!.secret;
        // A code works once: the three steps take the code before this one, this one and the next.
        Future<String> code(int step) async =>
            (await backend.staff('totp', [secret, DateTime.now().millisecondsSinceEpoch, step]))! as String;
        await twoFactor.enable('000000');
        final refused = app.container.read(twoFactorProvider).action.failure! as ApiFailure;
        expect(refused.field('code')?.code, 'wrong_code');
        await twoFactor.enable(await code(-1));
        expect(accountOf(app).twoFactorEnabled, isTrue);

        await app.container.read(sessionControllerProvider.notifier).signOut();
        await app.submitPassword(account.email, account.password);
        expect((app.session as SignInPending).step, SignInStep.code);
        app.watch(signInCodeProvider);
        await app.container.read(signInCodeProvider.notifier).submit(await code(0));
        expect(accountOf(app).twoFactorEnabled, isTrue);
        await app.container.read(twoFactorProvider.notifier).disable(await code(1));
        expect(accountOf(app).twoFactorEnabled, isFalse);
      });
    }

    test('verifies the new address of a merchant', () async {
      final account = await backend.newAccount(isMerchant: true);
      final app = RealApp();
      await app.signIn(account);
      app.watch(walletProvider);
      final email = LocalBackend.freshEmail('moved');
      await backend.staff('changeAccountEmail', [account.id, email]);
      final first = await backend.mailedLink(email, path: '/verify-email');
      // The change ended the session: the next call finds out.
      await app.container.read(walletProvider.notifier).refresh();
      expect((app.session as SignedOut).endedBy, isNotNull);

      await app.submitPassword(email, account.password);
      expect(app.container.read(verificationResendOfferedProvider), isTrue);
      app.watch(resendVerificationProvider);
      await app.container.read(resendVerificationProvider.notifier).submit();
      expect(app.container.read(resendVerificationProvider), isA<ActionDone<VerificationMail>>());
      final link = await backend.mailedLink(email, path: '/verify-email');
      expect(link, isNot(first));
      app.watch(verifyEmailProvider);
      await app.container.read(verifyEmailProvider.notifier).submit(app.pasted<VerifyEmailLinkDestination>(link).token);
      expect(accountOf(app).isEmailVerified, isTrue);
      expect(app.container.read(verificationResendOfferedProvider), isFalse);
    });

    test('signs in again as a merchant after the team changed the rank, and not at all while suspended', () async {
      final account = await backend.newAccount();
      final app = RealApp();
      await app.signIn(account);
      expect(await app.loaded(walletProvider), isA<RetailWallet>());
      await backend.staff('changeRank', [account.id, 'merchant']);
      await app.container.read(walletProvider.notifier).refresh();
      expect(app.session, isA<SignedOut>());
      await app.signIn(account);
      expect(await app.loaded(walletProvider), isA<MerchantWallet>());

      await backend.staff('setAccountStatus', [account.id, 'suspended']);
      await app.container.read(walletProvider.notifier).refresh();
      expect((app.session as SignedOut).endedBy, isNotNull);
      await app.submitPassword(account.email, account.password);
      expect(app.session, isA<SignedOut>());
      expect(app.container.read(passwordSignInProvider).failure, isA<ApiFailure>());
    });
  });
}

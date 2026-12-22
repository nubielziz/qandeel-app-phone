import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show KeepAliveLink;
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/format/phone/country.dart';
import 'package:imei_hub/core/links/whatsapp.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/data/api_auth_repository.dart';
import 'package:imei_hub/features/auth/domain/auth_repository.dart';
import 'package:imei_hub/features/auth/domain/link_exchange.dart';
import 'package:imei_hub/features/auth/domain/merchant_application.dart';
import 'package:imei_hub/features/auth/domain/person_details.dart';
import 'package:imei_hub/features/auth/domain/sign_in.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) => ApiAuthRepository(ref.watch(apiClientProvider)));

/// The password form. What comes next shows in the session: signed in, or one more step.
final class PasswordSignInController extends ActionNotifier<void> {
  /// The password is sent as typed.
  Future<void> submit(String email, String password) => perform(() async {
    final repository = ref.read(authRepositoryProvider);
    final humanCheck = ref.read(humanCheckProvider);
    final session = ref.read(sessionControllerProvider.notifier);
    final address = email.trim();
    _refuse(checkSignIn(address, password));
    final next = await repository.signIn(email: address, password: password, humanToken: await humanCheck.token());
    await _follow(session, next);
  });
}

final passwordSignInProvider = NotifierProvider.autoDispose<PasswordSignInController, ActionState<void>>(
  PasswordSignInController.new,
);

/// The two-step code of a pending sign-in. "Back to sign in" is the session's `signOut`.
final class SignInCodeController extends ActionNotifier<void> {
  Future<void> submit(String typed) => perform(
    () => _untilSignOut(ref, (cancellation) async {
      final repository = ref.read(authRepositoryProvider);
      final session = ref.read(sessionControllerProvider.notifier);
      final code = readCode(typed);
      if (code == null) throw const ValidationFailure([FieldFailure(field: 'code', code: 'code_shape')]);
      await repository.submitCode(code, cancellation: cancellation);
      await session.opened();
    }),
  );
}

final signInCodeProvider = NotifierProvider.autoDispose<SignInCodeController, ActionState<void>>(
  SignInCodeController.new,
);

/// The password that replaces a temporary one before the sign-in can go on.
final class NewPasswordController extends ActionNotifier<void> {
  Future<void> submit(String password, String confirmation) => perform(
    () => _untilSignOut(ref, (cancellation) async {
      final repository = ref.read(authRepositoryProvider);
      final session = ref.read(sessionControllerProvider.notifier);
      _refuse(checkNewPassword(password, confirmation));
      await _follow(session, await repository.changeTemporaryPassword(password, cancellation: cancellation));
    }),
  );
}

final newPasswordProvider = NotifierProvider.autoDispose<NewPasswordController, ActionState<void>>(
  NewPasswordController.new,
);

/// A request for an emailed link. Done holds the address it was asked for; `reset` is "use a different email".
abstract class _LinkRequestController extends ActionNotifier<String> {
  Future<void> _send(AuthRepository repository, String email, String humanToken);

  Future<void> submit(String email) => perform(() async {
    final repository = ref.read(authRepositoryProvider);
    final humanCheck = ref.read(humanCheckProvider);
    final address = email.trim();
    _refuse(checkLinkRequest(address));
    await _send(repository, address, await humanCheck.token());
    return address;
  });
}

/// "Email me a sign-in link".
final class SignInLinkRequestController extends _LinkRequestController {
  @override
  Future<void> _send(AuthRepository repository, String email, String humanToken) =>
      repository.requestSignInLink(email, humanToken: humanToken);
}

final signInLinkRequestProvider = NotifierProvider.autoDispose<SignInLinkRequestController, ActionState<String>>(
  SignInLinkRequestController.new,
);

/// "Forgot password": a link that sets one.
final class PasswordLinkRequestController extends _LinkRequestController {
  @override
  Future<void> _send(AuthRepository repository, String email, String humanToken) =>
      repository.requestPasswordLink(email, humanToken: humanToken);
}

final passwordLinkRequestProvider = NotifierProvider.autoDispose<PasswordLinkRequestController, ActionState<String>>(
  PasswordLinkRequestController.new,
);

/// The sign-up form. Done holds the address the link went to; no password is kept.
///
/// A refused form lists its wrong boxes in the order they are drawn, whether the app or the server refused it.
final class SignUpController extends ActionNotifier<String> {
  Future<void> submit(PersonDetails details, {required String email, required String password}) => perform(() async {
    final repository = ref.read(authRepositoryProvider);
    final humanCheck = ref.read(humanCheckProvider);
    final offered = await ref.read(offeredCountriesProvider.future);
    _refuse(checkDetails(details, offered, email: email, password: password));
    final address = email.trim();
    await repository.signUp(details.cleaned, email: address, password: password, humanToken: await humanCheck.token());
    return address;
  });
}

final signUpProvider = NotifierProvider.autoDispose<SignUpController, ActionState<String>>(SignUpController.new);

/// The button behind an emailed sign-in link. It runs only when the person asks: a link works once.
///
/// Done stays until `reset` or a sign-out, also with nobody watching and while the session changes under it: whoever has
/// shown it, or opens another link, calls `reset`. Done also when the link signed in and the account could not be read: the
/// session is then unreachable, and `restore` reads it. A failure is forgotten once nobody watches. A `409` means that another
/// account is signed in; the link is still good after signing out. A `410` means that the link is used up or too old.
final class LinkSignInController extends ActionNotifier<LinkExchange> {
  /// Holds the provider while a link is exchanged and while its result waits to be read.
  KeepAliveLink? _kept;

  @override
  ActionState<LinkExchange> build() {
    _kept = null;
    // A new build, not only an empty state: an exchange still under way then writes nothing over the next one.
    ref.onDispose(_onSignOut(ref, ref.invalidateSelf));
    return const ActionIdle();
  }

  /// [claimGuestOrders] is the box "add the orders I placed as a guest", ticked unless the person unticks it.
  Future<void> submit(String token, {bool claimGuestOrders = true}) async {
    if (state.isRunning) return;
    final ref = this.ref;
    _kept ??= ref.keepAlive();
    await perform(
      () => _untilSignOut(ref, (cancellation) async {
        final repository = ref.read(authRepositoryProvider);
        final session = ref.read(sessionControllerProvider.notifier);
        final container = ref.container;
        final exchange = await repository.exchangeSignInLink(
          token,
          claimGuestOrders: claimGuestOrders,
          cancellation: cancellation,
        );
        try {
          await _follow(session, exchange.next);
        } on Failure {
          // The link is spent and tells this only once: an account that cannot be read now is read by `restore`.
          final unread = container.read(sessionControllerProvider) is SessionUnreachable;
          if (exchange.next != SignInNext.done || !unread) rethrow;
        }
        final unfinished = exchange.unfinished;
        if (unfinished == null) return exchange;
        final offered = await container.read(offeredCountriesProvider.future);
        return exchange.copyWith(unfinished: unfinished.offeredIn(offered));
      }),
    );
    if (ref.mounted && state is! ActionDone<LinkExchange>) _letGo();
  }

  @override
  void reset() {
    super.reset();
    if (!state.isRunning) _letGo();
  }

  /// The account of the link is finished: nothing is left to confirm.
  void signUpFinished() {
    if (state case ActionDone(:final value) when value.unfinished != null) {
      state = ActionDone(value.copyWith(unfinished: null));
    }
  }

  void _letGo() {
    _kept?.close();
    _kept = null;
  }
}

final linkSignInProvider = NotifierProvider.autoDispose<LinkSignInController, ActionState<LinkExchange>>(
  LinkSignInController.new,
);

/// Finishes the signed-in account that a sign-up link made without its form. It can change the account's rank.
final class FinishSignUpController extends ActionNotifier<SignUpFinish> {
  @override
  ActionState<SignUpFinish> build() {
    // Starts again for another account, but not for the same one with a new rank: that is what finishing may bring.
    ref.watch(accountScopeOrNullProvider.select((scope) => scope?.accountId));
    return const ActionIdle();
  }

  Future<void> submit(PersonDetails details, String password) => perform(
    () => _untilSignOut(ref, (cancellation) async {
      final repository = ref.read(authRepositoryProvider);
      final session = ref.read(sessionControllerProvider.notifier);
      final container = ref.container;
      final offered = await ref.read(offeredCountriesProvider.future);
      _refuse(checkDetails(details, offered, password: password));
      try {
        await repository.finishSignUp(details.cleaned, password: password, cancellation: cancellation);
      } on ApiFailure catch (failure) {
        if (failure.status != 409) rethrow;
        // It has a password already (finished elsewhere), or the link's session is too old to finish.
        final before = container.read(sessionControllerProvider);
        await session.reloadAccount();
        // The account could not be read, so which of the two it is stays unknown.
        if (identical(container.read(sessionControllerProvider), before)) rethrow;
        if (container.read(accountProvider)?.hasPassword != true) {
          throw ApiFailure(status: failure.status, code: signUpTooOldCode, requestId: failure.requestId);
        }
        container.read(linkSignInProvider.notifier).signUpFinished();
        return SignUpFinish.alreadyFinished;
      }
      container.read(linkSignInProvider.notifier).signUpFinished();
      await session.opened();
      return SignUpFinish.finished;
    }),
  );
}

final finishSignUpProvider = NotifierProvider.autoDispose<FinishSignUpController, ActionState<SignUpFinish>>(
  FinishSignUpController.new,
);

/// The password behind a reset or invitation link. It signs nobody in; a `410` means that the link is used up or too old.
final class SetPasswordController extends ActionNotifier<void> {
  Future<void> submit(String token, String password, String confirmation) => perform(() async {
    final repository = ref.read(authRepositoryProvider);
    final session = ref.read(sessionControllerProvider.notifier);
    final signedIn = ref.read(accountProvider) != null;
    _refuse(checkConfirmation(password, confirmation));
    await repository.setPassword(token, password);
    // Every session of the link's account ended, maybe this one.
    if (signedIn) await session.reloadAccount();
  });
}

final setPasswordProvider = NotifierProvider.autoDispose<SetPasswordController, ActionState<void>>(
  SetPasswordController.new,
);

/// The button behind a verification link. It runs only when the person confirms: a link works once. A `410` means that
/// it is used up or too old.
final class VerifyEmailController extends ActionNotifier<void> {
  Future<void> submit(String token) => perform(() async {
    final repository = ref.read(authRepositoryProvider);
    final session = ref.read(sessionControllerProvider.notifier);
    final signedIn = ref.read(accountProvider) != null;
    await repository.verifyEmail(token);
    if (signedIn) await session.reloadAccount();
  });
}

final verifyEmailProvider = NotifierProvider.autoDispose<VerifyEmailController, ActionState<void>>(
  VerifyEmailController.new,
);

/// Whether "send the verification email again" is offered: to merchant ranks whose address is not verified.
final verificationResendOfferedProvider = Provider<bool>((ref) {
  final account = ref.watch(accountProvider);
  return account != null && account.family.isMerchant && !account.isEmailVerified;
});

/// Sends the verification email again. The API allows a few an hour and says in its `429` how long to wait.
final class ResendVerificationController extends ActionNotifier<VerificationMail> {
  @override
  ActionState<VerificationMail> build() {
    ref.watch(accountScopeOrNullProvider);
    return const ActionIdle();
  }

  Future<void> submit() => perform(
    () => _untilSignOut(ref, (cancellation) async {
      final repository = ref.read(authRepositoryProvider);
      final session = ref.read(sessionControllerProvider.notifier);
      try {
        await repository.resendVerification(cancellation: cancellation);
        return VerificationMail.sent;
      } on ApiFailure catch (failure) {
        if (failure.status != 409) rethrow;
        await session.reloadAccount();
        return VerificationMail.alreadyVerified;
      }
    }),
  );
}

final resendVerificationProvider =
    NotifierProvider.autoDispose<ResendVerificationController, ActionState<VerificationMail>>(
      ResendVerificationController.new,
    );

/// The team's WhatsApp number for merchant applications; null when the build has none, and support is the way then.
final merchantWhatsAppProvider = Provider<WhatsAppNumber?>(
  (ref) => WhatsAppNumber.tryParse(ref.watch(environmentProvider).merchantWhatsApp),
);

/// The application for a merchant account: the details go into a WhatsApp message, nothing to the API. Done holds whether
/// WhatsApp opened.
final class MerchantApplicationController extends ActionNotifier<bool> {
  Future<void> submit(PersonDetails details, {required String email}) => perform(() async {
    final number = ref.read(merchantWhatsAppProvider);
    final launcher = ref.read(externalLauncherProvider);
    final offered = await ref.read(offeredCountriesProvider.future);
    _refuse(checkDetails(details, offered, email: email));
    if (number == null) return false;
    final message = merchantMessage(details, email: email, countryName: countryName(details.country));
    return launcher.openOutside(number.chatLink(message));
  });
}

final merchantApplicationProvider = NotifierProvider.autoDispose<MerchantApplicationController, ActionState<bool>>(
  MerchantApplicationController.new,
);

/// Nothing is sent while a box is wrong.
void _refuse(List<FieldFailure> wrong) {
  if (wrong.isNotEmpty) throw ValidationFailure(wrong);
}

/// Hands the step of a sign-in answer to the one holder of the session.
Future<void> _follow(SessionController session, SignInNext next) async {
  switch (next) {
    case SignInNext.done:
      await session.opened();
    case SignInNext.totp:
      session.pending(SignInStep.code);
    case SignInNext.password:
      session.pending(SignInStep.newPassword);
    case SignInNext.unknown:
      throw const InvalidResponseFailure();
  }
}

/// Runs [action] with a request that a sign-out cancels, so a late answer never brings a session back.
Future<T> _untilSignOut<T>(Ref ref, Future<T> Function(RequestCancellation cancellation) action) async {
  final cancellation = RequestCancellation();
  final stop = _onSignOut(ref, cancellation.cancel);
  try {
    final value = await action(cancellation);
    if (cancellation.isCancelled) throw const CancelledFailure();
    return value;
  } finally {
    stop();
  }
}

/// Calls [then] when somebody signs out or the session ends, until the returned function is called. It listens on the
/// container: the listeners of a provider that nobody watches are paused.
void Function() _onSignOut(Ref ref, void Function() then) =>
    ref.container.listen(sessionControllerProvider, (previous, next) {
      // A start without a stored session is not a sign-out.
      if (next is SignedOut && previous is! SessionRestoring) then();
    }).close;

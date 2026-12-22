import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/emailed_link.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/navigation/leaving.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/domain/sign_in.dart';
import 'package:imei_hub/features/auth/presentation/link_outcome.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';

/// The page of an emailed verification link. It confirms the address and signs nobody in; nothing is sent before the tap.
///
/// Whoever confirms without being signed in proves the mailbox only: the API then ends the account's password and mails a link to
/// choose a new one. A visitor reads that before the tap and after it.
class VerifyEmailPage extends ConsumerStatefulWidget {
  const VerifyEmailPage({required this.token, super.key});

  /// Works once: never shown.
  final String token;

  @override
  ConsumerState<VerifyEmailPage> createState() => _VerifyEmailPageState();
}

class _VerifyEmailPageState extends ConsumerState<VerifyEmailPage> {
  static const _over = EdgeInsets.only(bottom: 12);

  /// Whether the new link was asked for here. The account page sends the same email, and its answer says nothing on this page.
  bool _asked = false;

  @override
  Widget build(BuildContext context) {
    ref
      ..listen(verifyEmailProvider, (_, now) {
        if (now.failure?.isSpentLink ?? false) Haptics.refusal();
      })
      ..listen(resendVerificationProvider, (_, now) {
        if (now case ActionDone(:final value) when _asked && context.isOpenPage) {
          NoticeHost.of(context).done(switch (value) {
            VerificationMail.sent => 'A new link is on its way to your email',
            VerificationMail.alreadyVerified => 'Your email is verified',
          });
          context.leavePage();
        }
      });
    final account = ref.watch(accountProvider);
    final visits = ref.watch(signedOutProvider);
    final state = ref.watch(verifyEmailProvider);
    return switch (state) {
      ActionDone() => LinkOutcome(
        stage: OrbitStage.completed,
        icon: LucideIcons.mail,
        title: 'Your email is verified',
        text: TextSpan(
          text: visits
              ? 'Your address is confirmed. Choose a new password with the link we just emailed you, then sign in to continue.'
              : 'Your address is confirmed.',
        ),
        actions: [
          account == null
              ? AppButton('Sign in', onTap: context.replaceBySignIn)
              : AppButton('Continue', onTap: context.leavePage),
        ],
      ),
      ActionFailed(:final failure) when failure.isSpentLink => _expired(account),
      _ => LinkOutcome(
        stage: OrbitStage.paid,
        icon: LucideIcons.mail,
        title: 'Confirm your email',
        text: const TextSpan(text: 'Confirm your email address for your IMEI-HUB account. This does not sign you in.'),
        body: visits
            ? const InfoLine(
                'You are not signed in on this phone. If you confirm now, your password stops working, two-step verification is '
                'turned off, and we email you a link to choose a new password. Sign in first to keep them.',
              )
            : null,
        refusal: Refusal.of(state.failure, padding: _over),
        actions: [
          AppButton(
            'Verify my email',
            busy: state.isRunning,
            onTap: () => ref.read(verifyEmailProvider.notifier).submit(widget.token),
          ),
          if (visits)
            AppButton(
              'Sign in first',
              kind: ButtonKind.text,
              // Over this page, which still has the link when the person comes back.
              onTap: state.isRunning ? null : () => Go.of(context).to(const AppDestination.signIn()),
            ),
        ],
      ),
    };
  }

  /// Only a merchant can ask for a new link here. A link that was used before may have done its work already.
  Widget _expired(AccountProfile? account) {
    final resend = ref.watch(resendVerificationProvider);
    // Stays busy while the page leaves.
    final resent = _asked && resend is ActionDone;
    final resends = resent || ref.watch(verificationResendOfferedProvider);
    final (hint, actions) = switch (account) {
      _ when resends => (
        'We can email you a new one. Copy the link in it and paste it on your account page.',
        [
          AppButton(
            'Send a new link',
            busy: resend.isRunning || resent,
            onTap: () {
              setState(() => _asked = true);
              unawaited(ref.read(resendVerificationProvider.notifier).submit());
            },
          ),
        ],
      ),
      AccountProfile(isEmailVerified: true) => (
        'The email of your account is verified already.',
        [AppButton('Continue', onTap: context.leavePage)],
      ),
      _ => (
        '${account == null ? 'You can still sign in. ' : ''}Contact support if you need a new link.',
        [
          if (account == null) AppButton('Sign in', onTap: context.replaceBySignIn),
          AppButton(
            'Contact support',
            kind: account == null ? ButtonKind.text : ButtonKind.primary,
            onTap: () => Go.of(context).to(const AppDestination.support()),
          ),
        ],
      ),
    };
    return LinkOutcome(
      stage: OrbitStage.rejected,
      icon: LucideIcons.mail,
      title: 'This link has expired',
      text: TextSpan(text: 'Verification links work once and last 1 hour. $hint'),
      body: resends ? const LinkWarning() : null,
      refusal: Refusal.of(_asked ? resend.failure : null, padding: _over),
      actions: actions,
    );
  }
}

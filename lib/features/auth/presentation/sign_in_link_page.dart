import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/navigation/leaving.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/domain/link_exchange.dart';
import 'package:imei_hub/features/auth/presentation/finish_sign_up_page.dart';
import 'package:imei_hub/features/auth/presentation/link_outcome.dart';
import 'package:imei_hub/features/auth/presentation/link_request_page.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:material_ui/material_ui.dart';

/// The page of an emailed sign-in link. The link works once, so nothing is sent before the person taps the button.
class SignInLinkPage extends ConsumerStatefulWidget {
  const SignInLinkPage({required this.token, super.key});

  /// Signs in whoever has it: never shown.
  final String token;

  @override
  ConsumerState<SignInLinkPage> createState() => _SignInLinkPageState();
}

class _SignInLinkPageState extends ConsumerState<SignInLinkPage> with SignsOut {
  bool _claims = true;

  /// The controller may still hold what an earlier link did: only what came of this one is shown.
  bool _asked = false;

  /// What this link did. It stays on screen while the page leaves, when the controller has forgotten it already.
  ActionDone<LinkExchange>? _result;

  void _submit() {
    final link = ref.read(linkSignInProvider.notifier)..reset();
    setState(() => _asked = true);
    unawaited(link.submit(widget.token, claimGuestOrders: _claims));
  }

  void _follow(ActionState<LinkExchange>? before, ActionState<LinkExchange> now) {
    if (!_asked) return;
    if (now is ActionDone<LinkExchange>) _result = now;
    if (!context.isOpenPage) return;
    switch (now) {
      case ActionDone(value: LinkExchange(:final unfinished?)):
        Navigator.pushReplacement(
          context,
          MaterialPageRoute<void>(builder: (_) => FinishSignUpPage(details: unfinished)),
        );
      case ActionDone(:final value) when !value.hasNews:
        // The link did its work and is used up, so only the account is read again.
        if (ref.read(sessionControllerProvider) is SessionUnreachable) {
          context.tellUnread(ref.read(sessionControllerProvider.notifier));
        }
        _leave();
      case ActionFailed(:final failure) when failure.isSpentLink:
        Haptics.refusal();
      // A sign-out makes the controller forget what the link did, and the link itself is used up.
      case ActionIdle() when before is ActionDone<LinkExchange>:
        context.replaceBySignIn();
      default:
    }
  }

  void _leave() {
    context.leavePage();
    ref.read(linkSignInProvider.notifier).reset();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(linkSignInProvider, _follow);
    final link = ref.watch(linkSignInProvider);
    final state = _result ?? (_asked ? link : const ActionIdle<LinkExchange>());
    return PopScope(
      // What the link does can be read only here, and only once.
      canPop: !state.isRunning,
      onPopInvokedWithResult: (left, _) {
        if (left) ref.read(linkSignInProvider.notifier).reset();
      },
      child: switch (state) {
        ActionDone(:final value) when value.unfinished == null && value.hasNews => _done(value),
        ActionFailed(:final failure) when failure.isSpentLink => _expired(),
        _ => _question(state),
      },
    );
  }

  Widget _question(ActionState<LinkExchange> state) {
    final failure = state.failure;
    final otherAccount = failure is ApiFailure && failure.status == 409;
    const padding = EdgeInsets.only(bottom: 12);
    return LinkOutcome(
      stage: OrbitStage.paid,
      icon: LucideIcons.link,
      title: 'You opened a sign-in link',
      text: const TextSpan(
        text:
            'Select the button to finish signing in. We ask you to confirm so that an email scanner cannot use the link up '
            'before you.',
      ),
      body: Surface(
        clips: true,
        child: CheckRow(
          sentence: const TextSpan(text: 'Add the orders I placed as a guest with this email'),
          on: _claims,
          onChanged: state is ActionIdle || state is ActionFailed ? (claims) => setState(() => _claims = claims) : null,
        ),
      ),
      refusal: otherAccount
          ? const Refusal(
              'Another account is signed in on this phone. Sign out of it first, then use this link.',
              padding: padding,
            )
          : Refusal.of(failure, padding: padding),
      actions: [
        otherAccount
            ? AppButton('Sign out', busy: signingOut, onTap: signOut)
            // Stays busy while the page goes on by itself.
            : AppButton('Sign in to IMEI-HUB', busy: state.isRunning || state is ActionDone, onTap: _submit),
      ],
    );
  }

  Widget _done(LinkExchange link) {
    // The code is the only step that a link can leave open.
    final pending = ref.watch(sessionControllerProvider) is SignInPending;
    return LinkOutcome(
      stage: OrbitStage.completed,
      icon: LucideIcons.link,
      title: pending ? 'One more step' : 'You are signed in',
      text: TextSpan(
        children: [
          if (link.openedFor case final email?) ...[
            const TextSpan(text: 'This link opened the account '),
            TextSpan(
              text: email,
              style: const TextStyle(color: AppColors.onStage, fontWeight: FontWeight.w600),
            ),
            TextSpan(text: pending ? '. It asks for the code of your authenticator app next.' : '.'),
          ] else
            TextSpan(
              text: pending
                  ? 'Your account asks for the code of your authenticator app next.'
                  : 'Your account is open on this phone.',
            ),
        ],
      ),
      body: link.hasOrderNews ? LinkNews(link) : null,
      actions: [
        AppButton('Continue', onTap: signingOut ? null : _leave),
        if (link.openedFor != null)
          AppButton('Not you? Sign out', kind: ButtonKind.text, busy: signingOut, onTap: signOut),
      ],
    );
  }

  Widget _expired() {
    final signedIn = ref.watch(accountProvider) != null;
    return LinkOutcome(
      stage: OrbitStage.rejected,
      icon: LucideIcons.link,
      title: 'This sign-in link has expired',
      text: TextSpan(
        text: signedIn
            ? 'Links work once and last 1 hour. You are signed in already, so you do not need a new one.'
            : 'Links work once and last 1 hour. Request a new one and we will email it right away.',
      ),
      actions: [
        signedIn
            ? AppButton('Continue', onTap: _leave)
            : AppButton(
                'Request a new link',
                onTap: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute<void>(builder: (_) => const LinkRequestPage.signIn()),
                ),
              ),
      ],
    );
  }
}

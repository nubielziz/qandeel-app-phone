import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/form_boxes.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/presentation/link_outcome.dart';
import 'package:imei_hub/features/auth/presentation/sign_in_form.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// The page of an emailed password link: a reset, or the invitation of an account that the team opened.
class SetPasswordPage extends ConsumerStatefulWidget {
  const SetPasswordPage({required this.token, super.key});

  /// Sets the password of the account for whoever has it: never shown.
  final String token;

  @override
  ConsumerState<SetPasswordPage> createState() => _SetPasswordPageState();
}

class _SetPasswordPageState extends ConsumerState<SetPasswordPage> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _boxes = FormBoxes(const ['password', 'confirm']);

  Future<void> _submit() async {
    if (_password.text.isEmpty) return;
    unawaited(ref.read(setPasswordProvider.notifier).submit(widget.token, _password.text, _confirm.text));
    await closeKeyboardOnceSent(() => mounted && ref.read(setPasswordProvider).isRunning);
  }

  void _follow(ActionState<void>? _, ActionState<void> now) {
    setState(() => _boxes.follow(now.failure));
    switch (now) {
      case ActionFailed(:final failure) when failure.isSpentLink:
        Haptics.refusal();
      case ActionDone():
        TextInput.finishAutofillContext();
        _password.clear();
        _confirm.clear();
      default:
    }
  }

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    _boxes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(setPasswordProvider, _follow);
    final state = ref.watch(setPasswordProvider);
    return PageSwap(
      child: switch (state) {
        ActionDone() => _done(),
        ActionFailed(:final failure) when failure.isSpentLink => LinkOutcome(
          stage: OrbitStage.rejected,
          icon: LucideIcons.lockKeyhole,
          title: 'This link has expired',
          text: const TextSpan(
            text: 'Links work once and last 1 hour. Request a new one and we will email it right away.',
          ),
          actions: [
            AppButton(
              'Request a new link',
              onTap: () => Go.of(context).to(const AppDestination.forgotPassword(), replace: true),
            ),
          ],
        ),
        _ => _form(busy: state.isRunning),
      },
    );
  }

  Widget _done() {
    // The link can belong to another account than the one that is signed in here, which stays.
    final signedIn = ref.watch(accountProvider) != null;
    return LinkOutcome(
      stage: OrbitStage.completed,
      icon: LucideIcons.lockKeyhole,
      title: 'Your password is saved',
      text: TextSpan(
        text: signedIn
            ? 'The account of this link was signed out on every device. Sign in to it with the new password.'
            : 'You were signed out on every device. Sign in with your new password.',
      ),
      actions: [
        signedIn
            ? AppButton('Continue', onTap: context.leavePage)
            : AppButton('Sign in', onTap: context.replaceBySignIn),
      ],
    );
  }

  Widget _form({required bool busy}) => AutofillGroup(
    onDisposeAction: AutofillContextAction.cancel,
    child: SignInForm(
      title: 'Choose a password',
      text: 'Pick a password for your account.',
      children: [
        _boxes.box(
          'password',
          AppField(
            controller: _password,
            focus: _boxes.focusOf('password'),
            label: 'New password',
            hint: '10 characters or more',
            icon: LucideIcons.lock,
            note: passwordRules,
            error: _boxes['password'],
            attempt: _boxes.attempt,
            secret: true,
            action: TextInputAction.next,
            autofill: const [AutofillHints.newPassword],
            // Whether both are alike is open again too.
            onChanged: (_) => setState(
              () => _boxes
                ..changed('password')
                ..changed('confirm'),
            ),
            // The next stop of the keyboard would be the eye of this box.
            onSubmitted: (_) => _boxes.focusOf('confirm').requestFocus(),
          ),
        ),
        const SizedBox(height: 16),
        _boxes.box(
          'confirm',
          AppField(
            controller: _confirm,
            focus: _boxes.focusOf('confirm'),
            label: 'Confirm new password',
            icon: LucideIcons.lock,
            error: _boxes['confirm'],
            attempt: _boxes.attempt,
            secret: true,
            action: TextInputAction.done,
            autofill: const [AutofillHints.newPassword],
            onChanged: (_) => setState(() => _boxes.changed('confirm')),
            onSubmitted: (_) => _submit(),
          ),
        ),
        const SizedBox(height: 24),
        Refusal.of(_boxes.refusal, padding: const EdgeInsets.only(bottom: 12)),
        AppButton('Save password', busy: busy, onTap: _password.text.isEmpty ? null : _submit),
      ],
    ),
  );
}

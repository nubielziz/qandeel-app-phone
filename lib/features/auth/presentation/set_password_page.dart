import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/presentation/link_form.dart';
import 'package:imei_hub/features/auth/presentation/link_outcome.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:material_ui/material_ui.dart';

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
  final _passwordFocus = FocusNode();
  final _confirmFocus = FocusNode();
  int _attempt = 0;

  static const _drawn = ['password', 'confirm'];

  Future<void> _submit() async {
    if (_password.text.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _attempt++);
    await ref.read(setPasswordProvider.notifier).submit(widget.token, _password.text, _confirm.text);
  }

  void _follow(ActionState<void>? _, ActionState<void> now) {
    switch (now) {
      case ActionFailed(:final failure) when failure.isSpentLink:
        Haptics.refusal();
      case ActionFailed(:final failure):
        final first = FormRefusal(failure, _drawn).first;
        if (first != null) (first == 'password' ? _passwordFocus : _confirmFocus).requestFocus();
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
    _passwordFocus.dispose();
    _confirmFocus.dispose();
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
        _ => _form(state),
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

  Widget _form(ActionState<void> state) {
    final refusal = FormRefusal(state.failure, _drawn);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AppPage(
      bar: const TopBar(''),
      child: AutofillGroup(
        onDisposeAction: AutofillContextAction.cancel,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 24 + MediaQuery.paddingOf(context).bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Transform.translate(
                  // The ring of the mark hangs over the edge of the text.
                  offset: const Offset(-4, 0),
                  child: Image.asset(
                    dark ? 'assets/images/logo-mark-inverse.webp' : 'assets/images/logo-mark.webp',
                    width: 72,
                    height: 54,
                    semanticLabel: 'IMEI-HUB',
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const FormTitle(title: 'Choose a password', text: 'Pick a password for your account.'),
              const SizedBox(height: 24),
              AppField(
                controller: _password,
                focus: _passwordFocus,
                label: 'New password',
                hint: '10 characters or more',
                icon: LucideIcons.lock,
                note: passwordRules,
                error: refusal['password'],
                attempt: _attempt,
                secret: true,
                action: TextInputAction.next,
                autofill: const [AutofillHints.newPassword],
                // The next stop of the keyboard would be the eye of this box.
                onSubmitted: (_) => _confirmFocus.requestFocus(),
              ),
              const SizedBox(height: 16),
              AppField(
                controller: _confirm,
                focus: _confirmFocus,
                label: 'Confirm new password',
                icon: LucideIcons.lock,
                error: refusal['confirm'],
                attempt: _attempt,
                secret: true,
                action: TextInputAction.done,
                autofill: const [AutofillHints.newPassword],
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 24),
              Refusal.of(refusal.rest, padding: const EdgeInsets.only(bottom: 12)),
              ListenableBuilder(
                listenable: _password,
                builder: (context, _) =>
                    AppButton('Save password', busy: state.isRunning, onTap: _password.text.isEmpty ? null : _submit),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

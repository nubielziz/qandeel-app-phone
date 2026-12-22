import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/form_boxes.dart';
import 'package:imei_hub/app/ui/common/form_frame.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/presentation/sign_in_form.dart';
import 'package:imei_hub/features/auth/presentation/two_step_frame.dart';

/// The step of a sign-in with a temporary password: the person chooses the password of the account. The app shows it
/// while the session waits for it.
class NewPasswordPage extends ConsumerStatefulWidget {
  const NewPasswordPage({super.key});

  @override
  ConsumerState<NewPasswordPage> createState() => _NewPasswordPageState();
}

class _NewPasswordPageState extends ConsumerState<NewPasswordPage> {
  final _boxes = FormBoxes(const ['password', 'confirm']);
  final _password = TextEditingController();
  final _confirmation = TextEditingController();

  @override
  void dispose() {
    _boxes.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    unawaited(ref.read(newPasswordProvider.notifier).submit(_password.text, _confirmation.text));
    await closeKeyboardOnceSent(() => mounted && ref.read(newPasswordProvider).isRunning);
  }

  void _answered(ActionState<void> state) {
    setState(() => _boxes.follow(state.failure));
    if (state is ActionDone) TextInput.finishAutofillContext();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(newPasswordProvider, (_, state) => _answered(state));
    final busy = ref.watch(newPasswordProvider).isRunning;
    return SignInStepFrame(
      child: FormFrame(
        padding: const EdgeInsets.fromLTRB(AppPage.side, 4, AppPage.side, 24),
        refusal: Refusal.of(_boxes.refusal),
        button: AppButton('Save and continue', onTap: _submit, busy: busy),
        child: IgnorePointer(
          ignoring: busy,
          child: AutofillGroup(
            onDisposeAction: AutofillContextAction.cancel,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const FormHead(
                  'Choose your own password',
                  'Our team gave you a temporary password. Choose a new one to continue.',
                ),
                _boxes.box(
                  'password',
                  AppField(
                    label: 'New password',
                    hint: '10 characters or more',
                    controller: _password,
                    focus: _boxes.focusOf('password'),
                    error: _boxes['password'],
                    attempt: _boxes.attempt,
                    note: passwordRules,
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
                const SizedBox(height: 14),
                _boxes.box(
                  'confirm',
                  AppField(
                    label: 'Confirm new password',
                    controller: _confirmation,
                    focus: _boxes.focusOf('confirm'),
                    error: _boxes['confirm'],
                    attempt: _boxes.attempt,
                    secret: true,
                    action: TextInputAction.done,
                    autofill: const [AutofillHints.newPassword],
                    onChanged: (_) => setState(() => _boxes.changed('confirm')),
                    onSubmitted: (_) => _submit(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

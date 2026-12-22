import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/presentation/sign_up_parts.dart';
import 'package:imei_hub/features/auth/presentation/two_step_frame.dart';

/// The step of a sign-in with a temporary password: the person chooses the password of the account. The app shows it
/// while the session waits for it.
class NewPasswordPage extends ConsumerStatefulWidget {
  const NewPasswordPage({super.key});

  @override
  ConsumerState<NewPasswordPage> createState() => _NewPasswordPageState();
}

class _NewPasswordPageState extends ConsumerState<NewPasswordPage> {
  final _focus = {'password': FocusNode(), 'confirm': FocusNode()};
  late final _answer = FormAnswer(_focus.keys);
  final _password = TextEditingController();
  final _confirmation = TextEditingController();

  @override
  void dispose() {
    for (final node in _focus.values) {
      node.dispose();
    }
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    unawaited(ref.read(newPasswordProvider.notifier).submit(_password.text, _confirmation.text));
    await closeKeyboardOnceSent(() => mounted && ref.read(newPasswordProvider).isRunning);
  }

  void _answered(ActionState<void> state) {
    setState(() => _answer.follow(state));
    if (state is ActionDone) TextInput.finishAutofillContext();
    if (state is ActionFailed) _answer.lead(_focus);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(newPasswordProvider, (_, state) => _answered(state));
    final busy = ref.watch(newPasswordProvider).isRunning;
    return SignInStepFrame(
      bottom: FormBar(
        refusal: _answer.refusal,
        button: AppButton('Save and continue', onTap: _submit, busy: busy),
      ),
      child: FormScroll(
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
                AppField(
                  label: 'New password',
                  hint: '10 characters or more',
                  controller: _password,
                  focus: _focus['password'],
                  error: _answer.errors['password'],
                  attempt: _answer.attempt,
                  note: passwordRules,
                  secret: true,
                  action: TextInputAction.next,
                  autofill: const [AutofillHints.newPassword],
                  // Whether both are alike is open again too.
                  onChanged: (_) => setState(
                    () => _answer
                      ..changed('password')
                      ..changed('confirm'),
                  ),
                  // The next stop of the keyboard would be the eye of this box.
                  onSubmitted: (_) => _focus['confirm']!.requestFocus(),
                ),
                const SizedBox(height: 14),
                AppField(
                  label: 'Confirm new password',
                  controller: _confirmation,
                  focus: _focus['confirm'],
                  error: _answer.errors['confirm'],
                  attempt: _answer.attempt,
                  secret: true,
                  action: TextInputAction.done,
                  autofill: const [AutofillHints.newPassword],
                  onChanged: (_) => setState(() => _answer.changed('confirm')),
                  onSubmitted: (_) => _submit(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

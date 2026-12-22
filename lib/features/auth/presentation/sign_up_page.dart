import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/security_check.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/antibot/turnstile_check.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/domain/person_details.dart';
import 'package:imei_hub/features/auth/presentation/person_form.dart';
import 'package:imei_hub/features/auth/presentation/sign_up_parts.dart';

/// Collects what an account needs and has a link sent that opens it.
class SignUpPage extends ConsumerStatefulWidget {
  const SignUpPage({required this.onLinkSent, super.key});

  /// Gets the address the link went to.
  final ValueChanged<String> onLinkSent;

  @override
  ConsumerState<SignUpPage> createState() => _SignUpPageState();
}

class _SignUpPageState extends ConsumerState<SignUpPage> {
  final _focus = {
    for (final box in [...PersonBoxes.names, 'email', 'password']) box: FocusNode(),
  };
  late final _answer = FormAnswer(_focus.keys);
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _check = GlobalKey();
  var _details = const PersonDetails();

  @override
  void dispose() {
    for (final node in _focus.values) {
      node.dispose();
    }
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _change(PersonDetails next) => setState(() {
    if (next.firstName != _details.firstName) _answer.changed('firstName');
    if (next.lastName != _details.lastName) _answer.changed('lastName');
    if (next.country != _details.country) _answer.changed('country');
    if (next.phone != _details.phone) _answer.changed('phone');
    _details = next;
  });

  Future<void> _submit() async {
    unawaited(ref.read(signUpProvider.notifier).submit(_details, email: _email.text, password: _password.text));
    await closeKeyboardOnceSent(() => mounted && ref.read(signUpProvider).isRunning);
  }

  void _answered(ActionState<String> state) {
    setState(() => _answer.follow(state));
    switch (state) {
      case ActionDone(value: final address):
        TextInput.finishAutofillContext();
        // It was sent, so it does not stay in the form.
        _password.clear();
        widget.onLinkSent(address);
      case ActionFailed():
        _answer.lead(_focus);
      case ActionIdle() || ActionRunning():
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(signUpProvider, (_, state) => _answered(state));
    final busy = ref.watch(signUpProvider).isRunning;
    final PersonDetails(:country) = _details;
    return AppPage(
      bar: const TopBar(''),
      bottom: FormBar(
        refusal: _answer.refusal,
        button: AppButton('Create account', onTap: _submit, busy: busy),
        last: context.largeText ? null : const _SignInLine(),
      ),
      child: ValueListenableBuilder(
        valueListenable: ref.watch(securityWidgetProvider).state,
        builder: (context, state, child) =>
            FormScroll(waiting: state == TurnstileState.needsPerson ? _check : null, child: child!),
        child: AutofillGroup(
          onDisposeAction: AutofillContextAction.cancel,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const FormHead(
                'Create your account',
                'Buy IMEI checks, unlocks and activations. Pay at checkout and follow every order.',
              ),
              PersonBoxes(
                details: _details,
                onChanged: _change,
                errors: _answer.errors,
                attempt: _answer.attempt,
                enabled: !busy,
                focus: _focus,
                email: AppField(
                  label: 'Email address',
                  hint: 'name@example.com',
                  controller: _email,
                  focus: _focus['email'],
                  error: _answer.errors['email'],
                  attempt: _answer.attempt,
                  keyboard: TextInputType.emailAddress,
                  action: TextInputAction.next,
                  autofill: const [AutofillHints.email],
                  onChanged: (_) => setState(() => _answer.changed('email')),
                  // The country is chosen in a sheet. Once it is, the next box to type in is the phone number.
                  onSubmitted: (_) => country.isEmpty ? null : _focus['phone']!.requestFocus(),
                ),
              ),
              const SizedBox(height: 14),
              IgnorePointer(
                ignoring: busy,
                child: ListenableBuilder(
                  listenable: _focus['password']!,
                  builder: (context, _) => AppField(
                    label: 'Password',
                    hint: '10 characters or more',
                    controller: _password,
                    focus: _focus['password'],
                    error: _answer.errors['password'],
                    attempt: _answer.attempt,
                    note: _focus['password']!.hasFocus ? passwordRules : null,
                    secret: true,
                    action: TextInputAction.done,
                    autofill: const [AutofillHints.newPassword],
                    onChanged: (_) => setState(() => _answer.changed('password')),
                    onSubmitted: (_) => _submit(),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SecurityCheckCard(key: _check),
              // Large text leaves no room for it under the button.
              if (context.largeText) const Padding(padding: EdgeInsets.only(top: 14), child: _SignInLine()),
            ],
          ),
        ),
      ),
    );
  }
}

/// The way to the sign-in for whoever has an account.
class _SignInLine extends StatelessWidget {
  const _SignInLine();

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 5,
    children: [
      Text(
        'Already have an account?',
        textAlign: TextAlign.center,
        style: AppType.body.copyWith(color: context.colors.inkSoft),
      ),
      LinkButton(
        'Sign in',
        style: AppType.bodyStrong,
        onTap: () => Go.of(context).to(const AppDestination.signIn(), replace: true),
      ),
    ],
  );
}

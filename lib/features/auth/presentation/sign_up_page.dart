import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/form_boxes.dart';
import 'package:imei_hub/app/ui/common/form_frame.dart';
import 'package:imei_hub/app/ui/common/person_boxes.dart';
import 'package:imei_hub/app/ui/common/security_check.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/domain/person_details.dart';
import 'package:imei_hub/features/auth/presentation/sign_in_form.dart';

/// Collects what an account needs and has a link sent that opens it.
class SignUpPage extends ConsumerStatefulWidget {
  const SignUpPage({required this.onLinkSent, super.key});

  /// Gets the address the link went to.
  final ValueChanged<String> onLinkSent;

  @override
  ConsumerState<SignUpPage> createState() => _SignUpPageState();
}

class _SignUpPageState extends ConsumerState<SignUpPage> {
  final _boxes = FormBoxes(const ['firstName', 'lastName', 'email', 'country', 'phone', 'password']);
  final _email = TextEditingController();
  final _password = TextEditingController();
  var _details = const PersonDetails();

  @override
  void dispose() {
    _boxes.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    unawaited(ref.read(signUpProvider.notifier).submit(_details, email: _email.text, password: _password.text));
    await closeKeyboardOnceSent(() => mounted && ref.read(signUpProvider).isRunning);
  }

  void _answered(ActionState<String> state) {
    setState(() => _boxes.follow(state.failure));
    if (state case ActionDone(value: final address)) {
      TextInput.finishAutofillContext();
      // It was sent, so it does not stay in the form.
      _password.clear();
      widget.onLinkSent(address);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(signUpProvider, (_, state) => _answered(state));
    final busy = ref.watch(signUpProvider).isRunning;
    return AppPage(
      bar: const TopBar(''),
      child: FormFrame(
        padding: const EdgeInsets.fromLTRB(AppPage.side, 4, AppPage.side, 24),
        refusal: Refusal.of(_boxes.refusal),
        button: AppButton('Create account', onTap: _submit, busy: busy),
        last: context.largeText ? null : const _SignInLine(),
        child: AutofillGroup(
          onDisposeAction: AutofillContextAction.cancel,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const FormHead(
                'Create your account',
                'Buy IMEI checks, unlocks and activations. Pay at checkout and follow every order.',
              ),
              // What is on its way does not change any more.
              IgnorePointer(
                ignoring: busy,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 14,
                  children: [
                    PersonBoxes(
                      details: _details,
                      boxes: _boxes,
                      onChanged: (details) => setState(() => _details = details),
                      email: _emailBox(),
                    ),
                    _boxes.box(
                      'password',
                      ListenableBuilder(
                        listenable: _boxes.focusOf('password'),
                        builder: (context, _) => _passwordBox(),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const SecurityCheckCard(),
              // Large text leaves no room for it under the button.
              if (context.largeText) const Padding(padding: EdgeInsets.only(top: 14), child: _SignInLine()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emailBox() => _boxes.box(
    'email',
    AppField(
      label: 'Email address',
      hint: 'name@example.com',
      controller: _email,
      focus: _boxes.focusOf('email'),
      error: _boxes['email'],
      attempt: _boxes.attempt,
      keyboard: TextInputType.emailAddress,
      action: TextInputAction.next,
      autofill: const [AutofillHints.email],
      onChanged: (_) => setState(() => _boxes.changed('email')),
      // The country is chosen in a sheet. Once it is, the next box to type in is the phone number.
      onSubmitted: (_) => _details.country.isEmpty ? null : _boxes.focusOf('phone').requestFocus(),
    ),
  );

  Widget _passwordBox() => AppField(
    label: 'Password',
    hint: '10 characters or more',
    controller: _password,
    focus: _boxes.focusOf('password'),
    error: _boxes['password'],
    attempt: _boxes.attempt,
    note: _boxes.focusOf('password').hasFocus ? passwordRules : null,
    secret: true,
    action: TextInputAction.done,
    autofill: const [AutofillHints.newPassword],
    onChanged: (_) => setState(() => _boxes.changed('password')),
    onSubmitted: (_) => _submit(),
  );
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

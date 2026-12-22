import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/security_check.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/domain/sign_in.dart';
import 'package:imei_hub/features/auth/presentation/link_request_page.dart';
import 'package:imei_hub/features/auth/presentation/sign_in_form.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:material_ui/material_ui.dart' show MaterialPageRoute;

/// The one sign-in form, for customers and merchants alike. What follows shows in the session, which the app's root listens to.
class SignInPage extends ConsumerStatefulWidget {
  const SignInPage({super.key, this.email = ''});

  /// An address that is already known, such as the one a new password was set for.
  final String email;

  @override
  ConsumerState<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends ConsumerState<SignInPage> {
  static const _emailBox = 'email';
  static const _passwordBox = 'password';

  late final _email = TextEditingController(text: widget.email);
  final _password = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  int _attempt = 0;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  /// A wrong address and a wrong password are answered alike, and the sentence for both stands under the password.
  static FormProblems _problemsOf(Failure? failure) => failure?.code == wrongCredentialsCode
      ? FormProblems({_passwordBox: failureText(failure!)})
      : FormProblems.of(failure, boxes: const [_emailBox, _passwordBox]);

  void _submit() {
    setState(() => _attempt++);
    unawaited(ref.read(passwordSignInProvider.notifier).submit(_email.text, _password.text));
  }

  void _answered(ActionState<void>? _, ActionState<void> now) {
    switch (now) {
      case ActionFailed(:final failure):
        switch (_problemsOf(failure).first) {
          case _emailBox:
            _emailFocus.requestFocus();
          case _passwordBox:
            _passwordFocus.requestFocus();
        }
      case ActionDone():
        // Now the phone may offer to keep the password.
        TextInput.finishAutofillContext();
        if (ref.read(sessionControllerProvider) is SignInPending) _password.clear();
      default:
    }
  }

  /// The app's root says why a session ended, but it does not know that this was only half a sign-in. A newer notice takes the
  /// place of the older one, so the person still reads one.
  void _sessionChanged(SessionState? before, SessionState now) {
    if (before is SignInPending && now is SignedOut && now.endedBy?.code == ApiCodes.unauthorized) {
      NoticeHost.of(context).problem('Your sign-in expired. Start again.');
    }
  }

  void _askForLink(LinkRequestPage Function(String email) page) =>
      unawaited(Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page(_email.text.trim()))));

  @override
  Widget build(BuildContext context) {
    ref
      ..listen(passwordSignInProvider, _answered)
      ..listen(sessionControllerProvider, _sessionChanged);
    final state = ref.watch(passwordSignInProvider);
    final problems = _problemsOf(state.failure);
    final colors = context.colors;
    return SignInForm(
      title: 'Sign in',
      text: 'Welcome back to your account.',
      foot: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 5,
        children: [
          Text('New here?', style: AppType.body.copyWith(color: colors.inkSoft)),
          LinkButton(
            'Create an account',
            style: AppType.bodyStrong,
            onTap: () => Go.of(context).to(const AppDestination.signUp(), replace: true),
          ),
        ],
      ),
      children: [
        AutofillGroup(
          // Only a sign-in that worked is worth keeping.
          onDisposeAction: AutofillContextAction.cancel,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              EmailField(
                controller: _email,
                focus: _emailFocus,
                error: problems[_emailBox],
                attempt: _attempt,
                autofill: const [AutofillHints.username, AutofillHints.email],
                onSubmitted: (_) => _passwordFocus.requestFocus(),
              ),
              const SizedBox(height: 16),
              AppField(
                label: 'Password',
                hint: 'Enter your password',
                icon: LucideIcons.lock,
                controller: _password,
                focus: _passwordFocus,
                error: problems[_passwordBox],
                attempt: _attempt,
                secret: true,
                action: TextInputAction.done,
                autofill: const [AutofillHints.password],
                onSubmitted: (_) => _submit(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Align(
          alignment: Alignment.centerLeft,
          child: LinkButton(
            'Forgot password?',
            onTap: () => _askForLink((email) => LinkRequestPage.password(email: email)),
          ),
        ),
        const SizedBox(height: 8),
        const SecurityCheckCard(),
        const SizedBox(height: 14),
        Refusal.of(problems.rest, padding: const EdgeInsets.only(bottom: 14)),
        AppButton('Sign in', onTap: _submit, busy: state.isRunning),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Row(
            spacing: 12,
            children: [
              const Expanded(child: _Line()),
              Text('or', style: AppType.small.copyWith(color: colors.inkFaint)),
              const Expanded(child: _Line()),
            ],
          ),
        ),
        AppButton(
          'Email me a sign-in link',
          icon: LucideIcons.mail,
          kind: ButtonKind.outline,
          onTap: () => _askForLink((email) => LinkRequestPage.signIn(email: email)),
        ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line();

  @override
  Widget build(BuildContext context) => ColoredBox(color: context.colors.lineStrong, child: const SizedBox(height: 1));
}

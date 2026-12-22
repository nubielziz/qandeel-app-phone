import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/form_boxes.dart';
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
  late final _email = TextEditingController(text: widget.email);
  final _password = TextEditingController();

  /// A wrong address and a wrong password are answered alike, and the sentence for both stands under the password.
  final _boxes = FormBoxes(const ['email', 'password'], codes: const {wrongCredentialsCode: 'password'});

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _boxes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    unawaited(ref.read(passwordSignInProvider.notifier).submit(_email.text, _password.text));
    await closeKeyboardOnceSent(() => mounted && ref.read(passwordSignInProvider).isRunning);
  }

  void _answered(ActionState<void>? _, ActionState<void> now) {
    setState(() => _boxes.follow(now.failure));
    if (now is! ActionDone) return;
    // Now the phone may offer to keep the password.
    TextInput.finishAutofillContext();
    if (ref.read(sessionControllerProvider) is SignInPending) _password.clear();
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
    final busy = ref.watch(passwordSignInProvider).isRunning;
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
                boxes: _boxes,
                onChanged: () => setState(() {}),
                autofill: const [AutofillHints.username, AutofillHints.email],
                onSubmitted: (_) => _boxes.focusOf('password').requestFocus(),
              ),
              const SizedBox(height: 16),
              _boxes.box(
                'password',
                AppField(
                  label: 'Password',
                  hint: 'Enter your password',
                  icon: LucideIcons.lock,
                  controller: _password,
                  focus: _boxes.focusOf('password'),
                  error: _boxes['password'],
                  attempt: _boxes.attempt,
                  secret: true,
                  action: TextInputAction.done,
                  autofill: const [AutofillHints.password],
                  onChanged: (_) => setState(() => _boxes.changed('password')),
                  onSubmitted: (_) => _submit(),
                ),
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
        Refusal.of(_boxes.refusal, padding: const EdgeInsets.only(bottom: 14)),
        AppButton('Sign in', onTap: _submit, busy: busy),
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

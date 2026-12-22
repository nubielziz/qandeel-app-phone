import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/form_boxes.dart';
import 'package:imei_hub/app/ui/common/form_frame.dart';
import 'package:imei_hub/app/ui/common/person_boxes.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/navigation/leaving.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/domain/link_exchange.dart';
import 'package:imei_hub/features/auth/domain/person_details.dart';
import 'package:imei_hub/features/auth/domain/sign_in.dart';
import 'package:imei_hub/features/auth/presentation/link_outcome.dart';
import 'package:imei_hub/features/auth/presentation/sign_in_form.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';

/// The form a sign-up link opens when it was not asked for on this phone: the account is there and signed in, but anybody could
/// have typed its details, so they are confirmed here and the password is chosen.
class FinishSignUpPage extends ConsumerStatefulWidget {
  const FinishSignUpPage({required this.details, super.key});

  /// What was typed in the sign-up form.
  final PersonDetails details;

  @override
  ConsumerState<FinishSignUpPage> createState() => _FinishSignUpPageState();
}

class _FinishSignUpPageState extends ConsumerState<FinishSignUpPage> with SignsOut {
  final _boxes = FormBoxes(const ['firstName', 'lastName', 'country', 'phone', 'password']);
  final _password = TextEditingController();
  late PersonDetails _details = widget.details;

  /// What the link did beside opening this form, when there is something to say.
  LinkExchange? _news;

  @override
  void initState() {
    super.initState();
    if (ref.read(linkSignInProvider) case ActionDone(:final value) when value.hasNews) _news = value;
  }

  Future<void> _submit() async {
    unawaited(ref.read(finishSignUpProvider.notifier).submit(_details, _password.text));
    await closeKeyboardOnceSent(() => mounted && ref.read(finishSignUpProvider).isRunning);
  }

  void _follow(ActionState<SignUpFinish>? _, ActionState<SignUpFinish> now) {
    if (!context.isOpenPage) return;
    setState(() => _boxes.follow(now.failure));
    switch (now) {
      case ActionDone(value: SignUpFinish.finished):
        TextInput.finishAutofillContext();
        NoticeHost.of(context).done('Your account is ready');
        _leave();
      case ActionDone(value: SignUpFinish.alreadyFinished):
        _password.clear();
      default:
    }
  }

  void _leave() {
    context.leavePage();
    ref.read(linkSignInProvider.notifier).reset();
  }

  @override
  void dispose() {
    _password.dispose();
    _boxes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref
      ..listen(finishSignUpProvider, _follow)
      ..listen(sessionControllerProvider, (_, session) {
        // Without its account the form is of no use, and its link is used up.
        switch (session) {
          case SignedOut():
            context.replaceBySignIn();
          case SessionUnreachable():
            context.tellUnread(ref.read(sessionControllerProvider.notifier));
            _leave();
          default:
        }
      });
    final state = ref.watch(finishSignUpProvider);
    return PopScope(
      onPopInvokedWithResult: (left, _) {
        if (left) ref.read(linkSignInProvider.notifier).reset();
      },
      child: PageSwap(
        child: switch (state) {
          ActionDone(value: SignUpFinish.alreadyFinished) => LinkOutcome(
            stage: OrbitStage.completed,
            icon: LucideIcons.userRound,
            title: 'Your account is ready',
            // It can be the one just typed, after an answer that was lost.
            text: const TextSpan(text: 'This account already has a password, so there is nothing left to finish.'),
            actions: [AppButton('Continue', onTap: _leave)],
          ),
          _ => _form(state),
        },
      ),
    );
  }

  Widget _form(ActionState<SignUpFinish> state) {
    // Stays busy while the page leaves.
    final busy = state.isRunning || state is ActionDone;
    return AppPage(
      bar: const TopBar(''),
      child: FormFrame(
        padding: const EdgeInsets.fromLTRB(AppPage.side, 4, AppPage.side, 24),
        refusal: Refusal.of(_boxes.refusal),
        // Too late to finish: that takes another link, which only a visitor can ask for.
        button: state.failure?.code == signUpTooOldCode
            ? AppButton('Sign out and request a new link', busy: signingOut, onTap: signOut)
            : AppButton('Finish creating account', busy: busy, onTap: signingOut ? null : _submit),
        child: AutofillGroup(
          onDisposeAction: AutofillContextAction.cancel,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const FormHead(
                'Finish creating your account',
                'Check these details. If they are not yours, change them.',
              ),
              if (_news case final news?) ...[
                LinkNews(
                  news,
                  signOut: AppButton(
                    'Not you? Sign out',
                    small: true,
                    kind: ButtonKind.outline,
                    busy: signingOut,
                    onTap: busy ? null : signOut,
                  ),
                ),
                const SizedBox(height: 20),
              ],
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
                    ),
                    _boxes.box(
                      'password',
                      AppField(
                        controller: _password,
                        focus: _boxes.focusOf('password'),
                        label: 'Password',
                        hint: '10 characters or more',
                        note: passwordRules,
                        error: _boxes['password'],
                        attempt: _boxes.attempt,
                        secret: true,
                        action: TextInputAction.done,
                        autofill: const [AutofillHints.newPassword],
                        onChanged: (_) => setState(() => _boxes.changed('password')),
                        onSubmitted: (_) => _submit(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/person_fields.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/navigation/leaving.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/domain/link_exchange.dart';
import 'package:imei_hub/features/auth/domain/person_details.dart';
import 'package:imei_hub/features/auth/domain/sign_in.dart';
import 'package:imei_hub/features/auth/presentation/link_form.dart';
import 'package:imei_hub/features/auth/presentation/link_outcome.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';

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
  late final _firstName = TextEditingController(text: widget.details.firstName);
  late final _lastName = TextEditingController(text: widget.details.lastName);
  final _password = TextEditingController();
  late final _boxes = {
    'firstName': _firstNameFocus,
    'lastName': _lastNameFocus,
    'phone': _phoneFocus,
    'password': _passwordFocus,
  };
  final _firstNameFocus = FocusNode();
  final _lastNameFocus = FocusNode();
  final _phoneFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _countryBox = GlobalKey();

  /// Holds the country and the phone number; the names are in their boxes.
  late PersonDetails _details = widget.details;
  int _attempt = 0;

  /// What the link did beside opening this form, when there is something to say.
  LinkExchange? _news;

  static const _drawn = ['firstName', 'lastName', 'country', 'phone', 'password'];

  @override
  void initState() {
    super.initState();
    if (ref.read(linkSignInProvider) case ActionDone(:final value) when value.hasNews) _news = value;
  }

  Future<void> _submit() async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _attempt++);
    await ref
        .read(finishSignUpProvider.notifier)
        .submit(_details.copyWith(firstName: _firstName.text, lastName: _lastName.text), _password.text);
  }

  void _follow(ActionState<SignUpFinish>? _, ActionState<SignUpFinish> now) {
    if (!context.isOpenPage) return;
    switch (now) {
      case ActionFailed(:final failure):
        final first = FormRefusal(failure, _drawn).first;
        _boxes[first]?.requestFocus();
        // A choice has no keyboard: it is only brought into view.
        if (first == 'country') Scrollable.ensureVisible(_countryBox.currentContext!);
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
    for (final box in [_firstName, _lastName, _password]) {
      box.dispose();
    }
    for (final focus in _boxes.values) {
      focus.dispose();
    }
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
            text: const TextSpan(
              text: 'This account already has a password, so there is nothing left to finish. What you typed here was not saved.',
            ),
            actions: [AppButton('Continue', onTap: _leave)],
          ),
          _ => _form(state),
        },
      ),
    );
  }

  Widget _form(ActionState<SignUpFinish> state) {
    final refusal = FormRefusal(state.failure, _drawn);
    // Stays busy while the page leaves.
    final busy = state.isRunning || state is ActionDone;
    final names = [
      AppField(
        controller: _firstName,
        focus: _firstNameFocus,
        label: 'First name',
        error: refusal['firstName'],
        attempt: _attempt,
        capitals: TextCapitalization.words,
        action: TextInputAction.next,
        autofill: const [AutofillHints.givenName],
      ),
      AppField(
        controller: _lastName,
        focus: _lastNameFocus,
        label: 'Last name',
        error: refusal['lastName'],
        attempt: _attempt,
        capitals: TextCapitalization.words,
        action: TextInputAction.next,
        autofill: const [AutofillHints.familyName],
      ),
    ];
    return AppPage(
      bar: const TopBar(''),
      bottom: BottomBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // On a small phone the keyboard leaves no room for both: while it is open, the boxes go first.
            Offstage(
              offstage: MediaQuery.viewInsetsOf(context).bottom > 0,
              child: Refusal.of(refusal.rest, padding: const EdgeInsets.only(bottom: 12)),
            ),
            // Too late to finish: that takes another link, which only a visitor can ask for.
            state.failure?.code == signUpTooOldCode
                ? AppButton('Sign out and request a new link', busy: signingOut, onTap: signOut)
                : AppButton('Finish creating account', busy: busy, onTap: signingOut ? null : _submit),
          ],
        ),
      ),
      child: AutofillGroup(
        onDisposeAction: AutofillContextAction.cancel,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AppPage.side, 4, AppPage.side, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const FormTitle(
                title: 'Finish creating your account',
                text: 'Check these details. If they are not yours, change them.',
              ),
              const SizedBox(height: 20),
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
              if (context.largeText) ...[
                names.first,
                const SizedBox(height: 14),
                names.last,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: names.first),
                    const SizedBox(width: 10),
                    Expanded(child: names.last),
                  ],
                ),
              const SizedBox(height: 14),
              CountryField(
                key: _countryBox,
                country: _details.country,
                offered: ref.watch(offeredCountriesProvider).value,
                error: refusal['country'],
                attempt: _attempt,
                onChanged: (code) => setState(() => _details = _details.choosingCountry(code)),
              ),
              const SizedBox(height: 14),
              PhoneField(
                value: _details.phone,
                country: _details.country,
                focus: _phoneFocus,
                error: refusal['phone'],
                attempt: _attempt,
                onChanged: (phone) => _details = _details.copyWith(phone: phone),
              ),
              const SizedBox(height: 14),
              AppField(
                controller: _password,
                focus: _passwordFocus,
                label: 'Password',
                hint: '10 characters or more',
                note: passwordRules,
                error: refusal['password'],
                attempt: _attempt,
                secret: true,
                action: TextInputAction.done,
                autofill: const [AutofillHints.newPassword],
                onSubmitted: (_) => _submit(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

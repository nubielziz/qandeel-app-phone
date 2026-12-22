import 'dart:async';

import 'package:flutter/services.dart' show TextCapitalization, TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/files.dart';
import 'package:imei_hub/app/ui/common/person_fields.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/links/whatsapp.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/domain/person_details.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';

/// How a merchant account is opened: the details go into a WhatsApp message to the team, which the person sends there.
class BecomeMerchantPage extends ConsumerWidget {
  const BecomeMerchantPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProvider);
    final number = ref.watch(merchantWhatsAppProvider);
    if (account != null && account.family.isMerchant) {
      return const _Message(
        icon: LucideIcons.store,
        title: 'You are a merchant already',
        text: 'You are signed in with a merchant account, so there is nothing left to apply for.',
      );
    }
    if (number == null) {
      return _Message(
        icon: LucideIcons.headset,
        title: 'Ask our team',
        text: 'Merchant accounts are opened by our team. Contact support and we will help you open yours.',
        actions: [
          AppButton(
            'Contact support',
            kind: ButtonKind.stage,
            onTap: () => Go.of(context).to(const AppDestination.support()),
          ),
        ],
      );
    }
    // The boxes start with the details of the account, so they end with it.
    return _Application(key: ValueKey(account?.scope), account: account, number: number);
  }
}

class _Application extends ConsumerStatefulWidget {
  const _Application({required this.account, required this.number, super.key});

  /// Null for a visitor.
  final AccountProfile? account;
  final WhatsAppNumber number;

  @override
  ConsumerState<_Application> createState() => _ApplicationState();
}

class _ApplicationState extends ConsumerState<_Application> {
  late final List<String> _names = (widget.account?.name.trim() ?? '').split(RegExp(r'\s+'));
  late final _firstName = TextEditingController(text: _names.first);
  late final _lastName = TextEditingController(text: _names.skip(1).join(' '));
  late final _email = TextEditingController(text: widget.account?.email);
  late PersonDetails _place = PersonDetails(
    phone: widget.account?.phone ?? '',
    country: widget.account?.country.toUpperCase() ?? '',
  );
  final _firstNameFocus = FocusNode();
  final _lastNameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _phoneFocus = FocusNode();
  final _country = GlobalKey();
  int _attempt = 0;

  @override
  void dispose() {
    for (final text in [_firstName, _lastName, _email]) {
      text.dispose();
    }
    for (final focus in [_firstNameFocus, _lastNameFocus, _emailFocus, _phoneFocus]) {
      focus.dispose();
    }
    super.dispose();
  }

  void _submit() {
    setState(() => _attempt++);
    unawaited(
      ref
          .read(merchantApplicationProvider.notifier)
          .submit(
            _place.copyWith(firstName: _firstName.text, lastName: _lastName.text),
            email: _email.text,
          ),
    );
  }

  void _answered(ActionState<bool>? _, ActionState<bool> now) {
    if (now case ActionFailed(failure: ValidationFailure(:final fields)) when fields.isNotEmpty) {
      _goTo(fields.first.field);
      Haptics.refusal();
    }
  }

  void _goTo(String field) {
    switch (field) {
      case 'firstName':
        _firstNameFocus.requestFocus();
      case 'lastName':
        _lastNameFocus.requestFocus();
      case 'email':
        _emailFocus.requestFocus();
      case 'phone':
        _phoneFocus.requestFocus();
      case 'country':
        // It has no text to type, so it is only brought into view.
        if (_country.currentContext case final context?) {
          unawaited(
            Scrollable.ensureVisible(
              context,
              alignment: 0.5,
              duration: context.motion(Motion.change),
              curve: Motion.changeCurve,
            ),
          );
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(merchantApplicationProvider, _answered);
    final state = ref.watch(merchantApplicationProvider);
    if (state case ActionDone(value: final opened)) return _done(context, opened: opened);
    final wrong = switch (state) {
      ActionFailed(failure: ValidationFailure(:final fields)) => {
        for (final field in fields.reversed) field.field: fieldText(field),
      },
      _ => const <String, String>{},
    };
    final colors = context.colors;
    final send = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton('Chat on WhatsApp', icon: LucideIcons.messageCircle, busy: state.isRunning, onTap: _submit),
        const SizedBox(height: 9),
        Text(
          'These details only go into the WhatsApp message.',
          textAlign: TextAlign.center,
          style: AppType.caption.copyWith(color: colors.inkFaint),
        ),
      ],
    );
    // With large text a bar and the keyboard would leave no room for the boxes: the button then ends the form.
    final large = context.largeText;
    return AppPage(
      bar: const TopBar(_title),
      bottom: large ? null : BottomBar(child: send),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppPage.side,
          6,
          AppPage.side,
          24 + (large ? MediaQuery.viewPaddingOf(context).bottom : 0),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 0, 2, 18),
              child: Text(
                'Merchant accounts are opened by our team. Message us on WhatsApp and a team member will complete the '
                'steps with you.',
                style: AppType.body.copyWith(color: colors.inkSoft),
              ),
            ),
            const _Steps(),
            const SizedBox(height: 22),
            ..._boxes(wrong),
            if (large) ...[const SizedBox(height: 22), send],
            if (widget.account == null) const _SignInInstead(),
          ],
        ),
      ),
    );
  }

  List<Widget> _boxes(Map<String, String> wrong) {
    final offered = ref.watch(offeredCountriesProvider).value;
    final place = offered == null ? _place : _place.offeredIn(offered);
    final first = AppField(
      label: 'First name',
      controller: _firstName,
      focus: _firstNameFocus,
      error: wrong['firstName'],
      attempt: _attempt,
      keyboard: TextInputType.name,
      action: TextInputAction.next,
      capitals: TextCapitalization.words,
      autofill: const [AutofillHints.givenName],
    );
    final last = AppField(
      label: 'Last name',
      controller: _lastName,
      focus: _lastNameFocus,
      error: wrong['lastName'],
      attempt: _attempt,
      keyboard: TextInputType.name,
      action: TextInputAction.next,
      capitals: TextCapitalization.words,
      autofill: const [AutofillHints.familyName],
    );
    return [
      if (context.largeText) ...[
        first,
        const SizedBox(height: 16),
        last,
      ] else
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: first),
            const SizedBox(width: 10),
            Expanded(child: last),
          ],
        ),
      const SizedBox(height: 16),
      AppField(
        label: 'Email address',
        controller: _email,
        focus: _emailFocus,
        error: wrong['email'],
        attempt: _attempt,
        keyboard: TextInputType.emailAddress,
        action: TextInputAction.next,
        autofill: const [AutofillHints.email],
        // The country between them is chosen, not typed.
        onSubmitted: (_) => _phoneFocus.requestFocus(),
      ),
      const SizedBox(height: 16),
      CountryField(
        key: _country,
        country: place.country,
        offered: offered,
        error: wrong['country'],
        attempt: _attempt,
        onChanged: (code) => setState(() => _place = _place.choosingCountry(code)),
      ),
      const SizedBox(height: 16),
      PhoneField(
        value: place.phone,
        country: place.country,
        focus: _phoneFocus,
        error: wrong['phone'],
        attempt: _attempt,
        action: TextInputAction.done,
        onChanged: (phone) => setState(() => _place = _place.copyWith(phone: phone)),
      ),
    ];
  }

  /// What is left to do in WhatsApp, or the number where WhatsApp did not open. The details stay for another try.
  Widget _done(BuildContext context, {required bool opened}) => _Message(
    icon: LucideIcons.messageCircle,
    title: opened ? 'Send the message in WhatsApp' : 'WhatsApp did not open',
    text: opened
        ? 'Your details are already written in it. Our team reviews the request and sends you a link to set your password.'
        : 'You can also message this number on WhatsApp: ${widget.number.display}',
    actions: [
      if (!opened)
        AppButton(
          'Copy the number',
          icon: LucideIcons.copy,
          kind: ButtonKind.stage,
          onTap: () => copyText(context, ref, widget.number.display, done: 'Number copied'),
        ),
      AppButton(opened ? 'Open WhatsApp again' : 'Try again', kind: ButtonKind.stageQuiet, onTap: _submit),
      Center(
        child: LinkButton(
          'Change my details',
          color: AppColors.onStage,
          onTap: ref.read(merchantApplicationProvider.notifier).reset,
        ),
      ),
    ],
  );
}

const _title = 'Become a merchant';

/// The page where there is nothing to fill in.
class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.title, required this.text, this.actions = const []});

  final LucideIcon icon;
  final String title;
  final String text;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => AppPage(
    bar: const TopBar(_title),
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(AppPage.side, 6, AppPage.side, 10 + MediaQuery.viewPaddingOf(context).bottom),
      child: Semantics(
        container: true,
        liveRegion: true,
        explicitChildNodes: true,
        child: StageMessage(icon: icon, title: title, text: text, actions: actions),
      ),
    ),
  );
}

class _Steps extends StatelessWidget {
  const _Steps();

  static const _steps = [
    'Fill in your details below.',
    'Press the WhatsApp button: your details are already written in the message. Send it.',
    'Our team reviews the request and sends you a link to set your password.',
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Surface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: const Text('How to apply', style: AppType.subheading)),
          for (final (index, step) in _steps.indexed) ...[
            SizedBox(height: index == 0 ? 12 : 13),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: colors.ink, shape: BoxShape.circle),
                    child: Text(
                      '${index + 1}',
                      textScaler: TextScaler.noScaling,
                      style: AppType.smallStrong.copyWith(fontWeight: FontWeight.w800, color: colors.page),
                    ),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Padding(padding: const EdgeInsets.only(top: 2), child: Text(step)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// A person with an account signs in: the details of the account are filled in then.
class _SignInInstead extends StatelessWidget {
  const _SignInInstead();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      children: [
        Text('Already have an account?', style: AppType.small.copyWith(color: context.colors.inkSoft)),
        LinkButton('Sign in', onTap: () => Go.of(context).to(const AppDestination.signIn())),
      ],
    ),
  );
}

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
  static const _boxes = {'firstName', 'lastName', 'email', 'country', 'phone'};

  late final List<String> _names = (widget.account?.name.trim() ?? '').split(RegExp(r'\s+'));
  late final _firstName = TextEditingController(text: _names.first);
  late final _lastName = TextEditingController(text: _names.skip(1).join(' '));
  late final _email = TextEditingController(text: widget.account?.email);
  late PersonDetails _place = PersonDetails(
    phone: widget.account?.phone ?? '',
    country: widget.account?.country.toUpperCase() ?? '',
  );

  /// The country is chosen in a sheet, so it has no focus.
  final _focus = {
    for (final box in _boxes.difference({'country'})) box: FocusNode(),
  };
  final _places = {for (final box in _boxes) box: GlobalKey()};
  int _attempt = 0;

  /// What is wrong with a box, until it is changed.
  final Map<String, String> _wrong = {};

  /// Whether WhatsApp opened at the last try. The answer stays on show while it is opened again.
  bool? _opened;

  @override
  void dispose() {
    for (final text in [_firstName, _lastName, _email]) {
      text.dispose();
    }
    for (final focus in _focus.values) {
      focus.dispose();
    }
    super.dispose();
  }

  void _submit() {
    setState(() {
      _attempt++;
      _wrong.clear();
    });
    unawaited(
      ref
          .read(merchantApplicationProvider.notifier)
          .submit(
            _place.copyWith(firstName: _firstName.text, lastName: _lastName.text),
            email: _email.text,
          ),
    );
  }

  void _answered(ActionState<bool> state) {
    switch (state) {
      case ActionDone(value: final opened):
        setState(() => _opened = opened);
      case ActionFailed(failure: ValidationFailure(:final fields)) when fields.isNotEmpty:
        setState(() {
          _opened = null;
          for (final field in fields) {
            _wrong[field.field] ??= fieldText(field);
          }
        });
        Haptics.refusal();
        unawaited(_leadTo(fields.first.field));
      case ActionIdle() || ActionRunning() || ActionFailed():
    }
  }

  /// Shows a box from its name down to what is wrong with it.
  Future<void> _leadTo(String box) async {
    _focus[box]?.requestFocus();
    // The focus itself scrolls only as far as the caret needs.
    await WidgetsBinding.instance.endOfFrame;
    final place = _places[box]?.currentContext;
    if (place == null || !place.mounted) return;
    await Scrollable.ensureVisible(
      place,
      alignment: 0.05,
      duration: place.motion(Motion.change),
      curve: Motion.changeCurve,
    );
  }

  void _changed(String box) {
    if (_wrong.remove(box) != null) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(merchantApplicationProvider, (_, state) => _answered(state));
    final busy = ref.watch(merchantApplicationProvider).isRunning;
    if (_opened case final opened?) return _done(context, opened: opened, busy: busy);
    final colors = context.colors;
    final send = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton('Chat on WhatsApp', icon: LucideIcons.messageCircle, busy: busy, onTap: _submit),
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
            AutofillGroup(onDisposeAction: AutofillContextAction.cancel, child: _form(context)),
            if (large) ...[const SizedBox(height: 22), send],
            if (widget.account == null) const _SignInInstead(),
          ],
        ),
      ),
    );
  }

  Widget _form(BuildContext context) {
    final offered = ref.watch(offeredCountriesProvider).value;
    final place = offered == null ? _place : _place.offeredIn(offered);
    final first = AppField(
      key: _places['firstName'],
      label: 'First name',
      controller: _firstName,
      focus: _focus['firstName'],
      error: _wrong['firstName'],
      attempt: _attempt,
      keyboard: TextInputType.name,
      action: TextInputAction.next,
      capitals: TextCapitalization.words,
      autofill: const [AutofillHints.givenName],
      onChanged: (_) => _changed('firstName'),
    );
    final last = AppField(
      key: _places['lastName'],
      label: 'Last name',
      controller: _lastName,
      focus: _focus['lastName'],
      error: _wrong['lastName'],
      attempt: _attempt,
      keyboard: TextInputType.name,
      action: TextInputAction.next,
      capitals: TextCapitalization.words,
      autofill: const [AutofillHints.familyName],
      onChanged: (_) => _changed('lastName'),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
          key: _places['email'],
          label: 'Email address',
          controller: _email,
          focus: _focus['email'],
          error: _wrong['email'],
          attempt: _attempt,
          keyboard: TextInputType.emailAddress,
          action: TextInputAction.next,
          autofill: const [AutofillHints.email],
          onChanged: (_) => _changed('email'),
          // The country between them is chosen, not typed.
          onSubmitted: (_) => _focus['phone']!.requestFocus(),
        ),
        const SizedBox(height: 16),
        CountryField(
          key: _places['country'],
          country: place.country,
          offered: offered,
          error: _wrong['country'],
          attempt: _attempt,
          onChanged: (code) => setState(() {
            _place = _place.choosingCountry(code);
            _wrong.remove('country');
          }),
        ),
        const SizedBox(height: 16),
        PhoneField(
          key: _places['phone'],
          value: place.phone,
          country: place.country,
          focus: _focus['phone'],
          error: _wrong['phone'],
          attempt: _attempt,
          action: TextInputAction.done,
          onChanged: (phone) => setState(() {
            _place = _place.copyWith(phone: phone);
            _wrong.remove('phone');
          }),
        ),
      ],
    );
  }

  /// What is left to do in WhatsApp, or the number where WhatsApp did not open. The details stay for another try.
  Widget _done(BuildContext context, {required bool opened, required bool busy}) => _Message(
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
      AppButton(opened ? 'Open WhatsApp again' : 'Try again', kind: ButtonKind.stageQuiet, busy: busy, onTap: _submit),
      Center(
        child: LinkButton(
          'Change my details',
          color: AppColors.onStage,
          onTap: busy ? null : () => setState(() => _opened = null),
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
        // Only a node with words of its own is read out when it appears.
        liveRegion: true,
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

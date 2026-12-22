import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:imei_hub/app/ui/common/form_boxes.dart';
import 'package:imei_hub/app/ui/common/form_frame.dart';
import 'package:imei_hub/app/ui/common/person_fields.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/account/application/profile_controllers.dart';
import 'package:imei_hub/features/account/domain/preferences_form.dart';
import 'package:imei_hub/features/account/domain/profile_form.dart';
import 'package:imei_hub/features/account/presentation/profile_email.dart';
import 'package:imei_hub/features/account/presentation/profile_head.dart';
import 'package:imei_hub/features/account/presentation/profile_parts.dart';
import 'package:imei_hub/features/account/presentation/profile_preferences.dart';
import 'package:imei_hub/features/account/presentation/profile_save_buttons.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';

/// The details of the signed-in account: what it can change itself, and what only the team can.
class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProvider);
    return account == null
        ? const AppPage(bar: TopBar('Profile'), child: SizedBox.shrink())
        // Another account starts with boxes of its own.
        : _Profile(account, key: ValueKey(account.scope));
  }
}

/// What a person types into or chooses, by the names the API gives the values. The order is the one on the page.
enum _Box { name, company, phone, country, taxId, address, currency }

class _Profile extends ConsumerStatefulWidget {
  const _Profile(this.account, {super.key});

  final AccountProfile account;

  @override
  ConsumerState<_Profile> createState() => _ProfileState();
}

class _ProfileState extends ConsumerState<_Profile> {
  final _scroll = ScrollController();
  final _boxes = FormBoxes([for (final box in _Box.values) box.name]);
  final _texts = {
    for (final box in const [_Box.name, _Box.company, _Box.taxId, _Box.address]) box: TextEditingController(),
  };
  String _phone = '';
  String _country = '';

  /// What the boxes were filled with.
  late ProfileForm _started;

  /// The preferences that were touched; an untouched one is null and shows what the account has.
  String? _currency;
  bool? _marketing;

  bool get _isMerchant => widget.account.family.isMerchant;

  ProfileForm get _form => _isMerchant
      ? ProfileForm.merchant(
          name: _texts[_Box.name]!.text,
          company: _texts[_Box.company]!.text,
          phone: _phone,
          country: _country,
          address: _texts[_Box.address]!.text,
          taxId: _texts[_Box.taxId]!.text,
        )
      : ProfileForm.retail(name: _texts[_Box.name]!.text, phone: _phone, country: _country);

  bool get _isProfileChanged => !_form.changesFrom(_started).isEmpty;

  @override
  void initState() {
    super.initState();
    _fill(widget.account);
    if (_isMerchant) return;
    // A new country gives the account another currency.
    ref.listenManual(preferencesFormProvider.select((form) => form.value?.currency), (_, _) {
      if (_currency != null) setState(() => _currency = null);
    });
  }

  @override
  void didUpdateWidget(_Profile old) {
    super.didUpdateWidget(old);
    // Changed somewhere else: what is being typed here stays.
    if (old.account != widget.account && !_isProfileChanged) _fill(widget.account);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _boxes.dispose();
    for (final text in _texts.values) {
      text.dispose();
    }
    super.dispose();
  }

  void _fill(AccountProfile account) {
    _started = ProfileForm.of(account);
    for (final (box, text) in [
      (_Box.name, account.name),
      (_Box.company, account.company),
      (_Box.taxId, account.taxId),
      (_Box.address, account.address),
    ]) {
      // The same text again would take the cursor out of a box that has the focus.
      if (_texts[box]!.text != text) _texts[box]!.text = text;
    }
    _phone = account.phone;
    _country = account.country;
  }

  /// A box that is being put right no longer says what was wrong with it.
  void _change(_Box box, [VoidCallback? change]) {
    // The list of a choice can stay open longer than the page.
    if (!mounted) return;
    setState(() {
      change?.call();
      _boxes.changed(box.name);
    });
  }

  void _discard() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _fill(widget.account);
      _currency = _marketing = null;
      _boxes.follow(null);
    });
  }

  Future<void> _save() async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _boxes.follow(null));
    final notices = NoticeHost.of(context);
    final form = _form;
    final started = _started;
    final currency = _currency;
    final marketing = _marketing;
    var said = 'Preferences saved';
    String? pricesNowIn;

    if (!form.changesFrom(started).isEmpty) {
      said = _isMerchant ? 'Profile updated' : 'Profile saved';
      final saver = ref.read(profileSaveProvider.notifier);
      final result = await _endOf(profileSaveProvider, saver.save(form, from: started));
      if (result == null) return;
      if (result case ChangesSaved(pricesNowIn: final given)) pricesNowIn = given;
      final account = mounted ? ref.read(accountProvider) : null;
      if (account != null) setState(() => _fill(account));
    }

    // Read now: a new country may have changed the currency they start from.
    final before = !mounted || _isMerchant ? null : ref.read(preferencesFormProvider).value;
    if (before != null) {
      final chosen = _with(before, currency: currency, marketing: marketing);
      if (!chosen.changesFrom(before).isEmpty) {
        final saver = ref.read(preferencesSaveProvider.notifier);
        if (await _endOf(preferencesSaveProvider, saver.save(chosen, from: before)) == null) {
          if (mounted) setState(() => _currency = currency);
          return;
        }
        if (chosen.currency != before.currency) pricesNowIn = chosen.currency;
      }
      if (mounted) setState(() => _currency = _marketing = null);
    }
    Haptics.success();
    notices.done(pricesNowIn == null ? said : '$said. Prices are now shown in $pricesNowIn.');
  }

  /// How a save ends; null when it was refused, which is said here, or when it belongs to nobody any more.
  ///
  /// The page can be closed meanwhile. The save goes on, so its state is not read through the page.
  Future<SaveResult?> _endOf(ProviderListenable<ActionState<SaveResult>> save, Future<void> running) async {
    final notices = NoticeHost.of(context);
    final states = ProviderScope.containerOf(context, listen: false).listen(save, (_, _) {});
    await running;
    final end = states.read();
    states.close();
    if (end case ActionFailed(:final failure)) {
      mounted ? setState(() => _boxes.follow(failure)) : notices.problem(failureText(failure));
    }
    return end is ActionDone<SaveResult> ? end.value : null;
  }

  static PreferencesForm _with(PreferencesForm form, {String? currency, bool? marketing}) =>
      form.copyWith(currency: currency ?? form.currency, marketingOptIn: marketing ?? form.marketingOptIn);

  Future<void> _askToLeave() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final leaves = await showSheet<bool>(
      context,
      label: 'Leave without saving',
      builder: (context) => SheetMessage(
        title: 'Leave without saving?',
        text: 'Your changes are not saved yet.',
        actions: [
          AppButton('Discard changes', kind: ButtonKind.danger, onTap: () => Navigator.pop(context, true)),
          AppButton('Keep editing', kind: ButtonKind.outline, onTap: () => Navigator.pop(context)),
        ],
      ),
    );
    if (mounted && (leaves ?? false)) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final savesProfile = ref.watch(profileSaveProvider).isRunning;
    final savesPreferences = ref.watch(preferencesSaveProvider).isRunning;
    final saving = savesProfile || savesPreferences;
    final preferences = _isMerchant ? null : ref.watch(preferencesFormProvider);
    final isProfileChanged = _isProfileChanged;
    final arePreferencesChanged = switch (preferences?.value) {
      final before? => !_with(before, currency: _currency, marketing: _marketing).changesFrom(before).isEmpty,
      null => false,
    };
    final changed = isProfileChanged || arePreferencesChanged;
    return PopScope(
      // What is on its way goes on without the page. Preferences that still wait for the profile do not.
      canPop: (!isProfileChanged || savesProfile) && (!arePreferencesChanged || savesPreferences),
      onPopInvokedWithResult: (left, _) {
        if (!left) _askToLeave();
      },
      child: AppPage(
        child: FormFrame.around(
          refusal: Refusal.of(_boxes.refusal),
          hint: Text(
            changed ? 'Review your changes before saving.' : 'No changes to save.',
            textAlign: TextAlign.center,
            style: AppType.small.copyWith(color: changed ? context.colors.inkSoft : context.colors.inkFaint),
          ),
          button: ProfileSaveButtons(
            label: _isMerchant ? 'Save changes' : 'Save profile',
            changed: changed,
            saving: saving,
            onSave: _save,
            onDiscard: _discard,
          ),
          scroll: (end) => CustomScrollView(
            controller: _scroll,
            slivers: [
              PinnedHeaderSliver(child: ProfileBar(scroll: _scroll)),
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    ProfileHead(widget.account),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(AppPage.side, 22, AppPage.side, 20),
                      // Nobody types into what is being sent.
                      child: ExcludeFocus(
                        excluding: saving,
                        child: AbsorbPointer(
                          absorbing: saving,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: _isMerchant ? _merchant() : _customer(preferences!),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (end != null) SliverToBoxAdapter(child: end),
            ],
          ),
        ),
      ),
    );
  }

  static const _between = SizedBox(height: 16);

  List<Widget> _merchant() => [
    const PartTitle('Personal information', note: 'Keep your account details up to date.'),
    _name(),
    _between,
    ProfileEmail(widget.account),
    _between,
    _text(
      _Box.company,
      'Company',
      optional: true,
      next: _Box.phone,
      capitals: TextCapitalization.words,
      autofill: AutofillHints.organizationName,
    ),
    _between,
    _phoneBox('Phone number', next: _Box.taxId),
    _between,
    _countryBox('Country / Region'),
    _between,
    _text(_Box.taxId, 'Tax ID', optional: true, next: _Box.address),
    _between,
    _text(
      _Box.address,
      'Address',
      optional: true,
      lines: 3,
      capitals: TextCapitalization.sentences,
      autofill: AutofillHints.fullStreetAddress,
    ),
    const SizedBox(height: 28),
    const PartTitle('Account details', note: 'These details are managed by our team.'),
    _Details(widget.account),
  ];

  List<Widget> _customer(AsyncValue<PreferencesForm?> preferences) => [
    _name(),
    _between,
    _phoneBox('Phone'),
    _between,
    _countryBox('Country', note: 'Changing it can change the currency of the shop prices.'),
    _between,
    ProfileEmail(widget.account),
    const SizedBox(height: 28),
    const PartTitle('Preferences', note: 'These choices are saved to your account.'),
    _boxes.box(
      _Box.currency.name,
      ProfilePreferences(
        form: preferences.whenData((form) => _with(form!, currency: _currency, marketing: _marketing)),
        error: _boxes[_Box.currency.name],
        onCurrency: (code) => _change(_Box.currency, () => _currency = code),
        onMarketing: (on) => setState(() => _marketing = on),
      ),
    ),
  ];

  Widget _name() => _text(
    _Box.name,
    'Full name',
    next: _isMerchant ? _Box.company : _Box.phone,
    capitals: TextCapitalization.words,
    autofill: AutofillHints.name,
  );

  Widget _text(
    _Box box,
    String label, {
    bool optional = false,
    _Box? next,
    int lines = 1,
    TextCapitalization capitals = TextCapitalization.none,
    String? autofill,
  }) => _boxes.box(
    box.name,
    AppField(
      label: label,
      optional: optional,
      controller: _texts[box]!,
      focus: _boxes.focusOf(box.name),
      error: _boxes[box.name],
      attempt: _boxes.attempt,
      lines: lines,
      capitals: capitals,
      autofill: autofill == null ? null : [autofill],
      action: next == null ? null : TextInputAction.next,
      onChanged: (_) => _change(box),
      // Past what is not typed: the country, and the button under an address that is not verified yet.
      onSubmitted: next == null ? null : (_) => _boxes.focusOf(next.name).requestFocus(),
    ),
  );

  Widget _phoneBox(String label, {_Box? next}) => _boxes.box(
    _Box.phone.name,
    PhoneField(
      label: label,
      optional: true,
      value: _phone,
      country: _country,
      focus: _boxes.focusOf(_Box.phone.name),
      error: _boxes[_Box.phone.name],
      attempt: _boxes.attempt,
      action: next == null ? TextInputAction.done : TextInputAction.next,
      onChanged: (number) => _change(_Box.phone, () => _phone = number),
      onSubmitted: next == null ? null : (_) => _boxes.focusOf(next.name).requestFocus(),
    ),
  );

  Widget _countryBox(String label, {String? note}) => _boxes.box(
    _Box.country.name,
    CountryField(
      label: label,
      country: _country,
      offered: ref.watch(profileCountriesProvider).value,
      note: note,
      error: _boxes[_Box.country.name],
      attempt: _boxes.attempt,
      onChanged: (code) => _change(_Box.country, () => _country = code),
    ),
  );
}

/// What only the team can change.
class _Details extends StatelessWidget {
  const _Details(this.account);

  final AccountProfile account;

  @override
  Widget build(BuildContext context) => DetailsCard(
    rows: [
      if (account.username.isNotEmpty) ValueRow('Username', account.username),
      ValueRow('Rank', account.rank.name),
      ValueRow('Member since', formatDate(account.createdAt)),
      if (_badgeOf(account.status) case final badge?)
        MergeSemantics(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 10),
            // A badge without room beside its name stands under it.
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 6,
              children: [
                Text('Account status', style: AppType.body.copyWith(color: context.colors.inkSoft)),
                badge,
              ],
            ),
          ),
        ),
    ],
  );

  static Widget? _badgeOf(AccountStatus status) => switch (status) {
    AccountStatus.active => const StateBadge('Active', tone: Tone.success, icon: LucideIcons.check),
    AccountStatus.suspended => const StateBadge('Suspended', tone: Tone.warning, icon: LucideIcons.ban),
    AccountStatus.blocked => const StateBadge('Blocked', tone: Tone.danger, icon: LucideIcons.ban),
    AccountStatus.anonymized => const StateBadge('Closed'),
    AccountStatus.unknown => null,
  };
}

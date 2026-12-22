import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/person_fields.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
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
import 'package:imei_hub/features/account/presentation/profile_save_bar.dart';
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
  final _places = {for (final box in _Box.values) box: GlobalKey()};
  final _focus = {for (final box in _Box.values) box: FocusNode()};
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

  Map<_Box, String> _errors = const {};
  Failure? _refused;
  int _attempt = 0;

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
    // A new country gives the account another currency.
    ref.listenManual(preferencesFormProvider.select((form) => form.value?.currency), (before, now) {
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
    for (final part in [..._focus.values, ..._texts.values]) {
      part.dispose();
    }
    super.dispose();
  }

  void _fill(AccountProfile account) {
    _started = ProfileForm.of(account);
    _texts[_Box.name]!.text = account.name;
    _texts[_Box.company]!.text = account.company;
    _texts[_Box.taxId]!.text = account.taxId;
    _texts[_Box.address]!.text = account.address;
    _phone = account.phone;
    _country = account.country;
  }

  /// A box that is being put right no longer says what was wrong with it.
  void _change(_Box box, VoidCallback change) => setState(() {
    change();
    _errors = {..._errors}..remove(box);
  });

  void _discard() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _fill(widget.account);
      _currency = _marketing = null;
      _errors = const {};
      _refused = null;
    });
  }

  Future<void> _save() async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _attempt++;
      _errors = const {};
      _refused = null;
    });
    final notices = NoticeHost.of(context);
    final form = _form;
    final currency = _currency;
    final marketing = _marketing;
    var said = _isMerchant ? 'Profile updated' : 'Profile saved';
    String? pricesNowIn;

    if (form.changesFrom(_started).isEmpty) {
      said = 'Preferences saved';
    } else {
      await ref.read(profileSaveProvider.notifier).save(form, from: _started);
      if (!mounted) return;
      final result = _resultOf(ref.read(profileSaveProvider));
      if (result == null) return;
      if (result case ChangesSaved(pricesNowIn: final given)) pricesNowIn = given;
      setState(() => _fill(ref.read(accountProvider)!));
    }

    // Read now: a new country may have changed the currency they start from.
    final before = _isMerchant ? null : ref.read(preferencesFormProvider).value;
    if (before != null) {
      final chosen = _with(before, currency: currency, marketing: marketing);
      if (!chosen.changesFrom(before).isEmpty) {
        await ref.read(preferencesSaveProvider.notifier).save(chosen, from: before);
        if (!mounted) return;
        if (_resultOf(ref.read(preferencesSaveProvider)) == null) {
          setState(() => _currency = currency);
          return;
        }
        if (chosen.currency != before.currency) pricesNowIn = chosen.currency;
      }
      setState(() => _currency = _marketing = null);
    }
    notices.done(pricesNowIn == null ? said : '$said. Prices are now shown in $pricesNowIn.');
  }

  /// How a save ended; null when it was refused, which the page then says, or when it belongs to nobody any more.
  SaveResult? _resultOf(ActionState<SaveResult> save) {
    if (save case ActionFailed(:final failure)) _refuse(failure);
    return save is ActionDone<SaveResult> ? save.value : null;
  }

  void _refuse(Failure failure) {
    final fields = switch (failure) {
      ApiFailure(:final fields) || ValidationFailure(:final fields) => fields,
      _ => const <FieldFailure>[],
    };
    final errors = {
      for (final box in _Box.values)
        if (fields.where((field) => field.field == box.name).firstOrNull case final field?) box: fieldText(field),
    };
    setState(() {
      _errors = errors;
      _refused = errors.isEmpty ? failure : null;
    });
    if (errors.isEmpty) return;
    // Once the boxes take the focus again.
    WidgetsBinding.instance.addPostFrameCallback((_) => _lead(errors.keys.first));
  }

  /// Leads to a box: into the ones that are typed, else only to where it is.
  void _lead(_Box box) {
    if (!mounted) return;
    final typed = _focus[box]!;
    if (typed.context != null) return typed.requestFocus();
    Scrollable.ensureVisible(
      _places[box]!.currentContext!,
      alignment: 0.5,
      duration: context.motion(Motion.enter),
      curve: Motion.enterCurve,
    );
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
    final saving = ref.watch(profileSaveProvider).isRunning || ref.watch(preferencesSaveProvider).isRunning;
    final preferences = _isMerchant ? null : ref.watch(preferencesFormProvider);
    final changed =
        _isProfileChanged ||
        switch (preferences?.value) {
          final before? => !_with(before, currency: _currency, marketing: _marketing).changesFrom(before).isEmpty,
          null => false,
        };
    return PopScope(
      // A save that is on its way goes on without the page.
      canPop: !changed || saving,
      onPopInvokedWithResult: (left, _) {
        if (!left) _askToLeave();
      },
      child: AppPage(
        bottom: ProfileSaveBar(
          label: _isMerchant ? 'Save changes' : 'Save profile',
          changed: changed,
          saving: saving,
          refused: _refused,
          onSave: _save,
          onDiscard: _discard,
        ),
        child: CustomScrollView(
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
          ],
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
      'Company (optional)',
      next: _Box.phone,
      capitals: TextCapitalization.words,
      autofill: AutofillHints.organizationName,
    ),
    _between,
    _phoneBox('Phone number (optional)', next: _Box.taxId),
    _between,
    _countryBox('Country / Region'),
    _between,
    _text(_Box.taxId, 'Tax ID (optional)', next: _Box.address),
    _between,
    _text(
      _Box.address,
      'Address (optional)',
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
    _phoneBox('Phone (optional)'),
    _between,
    _countryBox('Country', note: 'Changing it can change the currency of the shop prices.'),
    _between,
    ProfileEmail(widget.account),
    const SizedBox(height: 28),
    const PartTitle('Preferences', note: 'These choices are saved to your account.'),
    ProfilePreferences(
      key: _places[_Box.currency],
      form: preferences.whenData((form) => _with(form!, currency: _currency, marketing: _marketing)),
      error: _errors[_Box.currency],
      onCurrency: (code) => _change(_Box.currency, () => _currency = code),
      onMarketing: (on) => setState(() => _marketing = on),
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
    _Box? next,
    int lines = 1,
    TextCapitalization capitals = TextCapitalization.none,
    String? autofill,
  }) => AppField(
    key: _places[box],
    label: label,
    controller: _texts[box]!,
    focus: _focus[box],
    error: _errors[box],
    attempt: _attempt,
    lines: lines,
    capitals: capitals,
    autofill: autofill == null ? null : [autofill],
    action: next == null ? null : TextInputAction.next,
    onChanged: (_) => _change(box, () {}),
    // Not to the button at the start of the telephone number.
    onSubmitted: next == null ? null : (_) => _focus[next]!.requestFocus(),
  );

  Widget _phoneBox(String label, {_Box? next}) => PhoneField(
    key: _places[_Box.phone],
    label: label,
    value: _phone,
    country: _country,
    focus: _focus[_Box.phone],
    error: _errors[_Box.phone],
    attempt: _attempt,
    action: next == null ? TextInputAction.done : TextInputAction.next,
    onChanged: (number) => _change(_Box.phone, () => _phone = number),
    onSubmitted: next == null ? null : (_) => _focus[next]!.requestFocus(),
  );

  Widget _countryBox(String label, {String? note}) => CountryField(
    key: _places[_Box.country],
    label: label,
    country: _country,
    offered: ref.watch(profileCountriesProvider).value,
    note: note,
    error: _errors[_Box.country],
    attempt: _attempt,
    onChanged: (code) => _change(_Box.country, () => _country = code),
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
      if (account.status != AccountStatus.unknown)
        MergeSemantics(
          child: Row(
            children: [
              Expanded(
                child: Text('Account status', style: AppType.body.copyWith(color: context.colors.inkSoft)),
              ),
              const SizedBox(width: 16),
              switch (account.status) {
                AccountStatus.active => const StateBadge('Active', tone: Tone.success, icon: LucideIcons.check),
                AccountStatus.suspended => const StateBadge('Suspended', tone: Tone.warning, icon: LucideIcons.ban),
                AccountStatus.blocked => const StateBadge('Blocked', tone: Tone.danger, icon: LucideIcons.ban),
                AccountStatus.anonymized || AccountStatus.unknown => const StateBadge('Closed'),
              },
            ],
          ),
        ),
    ],
  );
}

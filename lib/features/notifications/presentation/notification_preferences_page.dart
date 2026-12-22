import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/between.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/once.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/remark.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/notifications/application/preferences_controllers.dart';
import 'package:imei_hub/features/notifications/domain/notification_preferences.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:material_ui/material_ui.dart';

/// What a merchant is told by email. A switch is saved as soon as it moves, the amount with a button of its own.
class NotificationPreferencesPage extends ConsumerWidget {
  const NotificationPreferencesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppPage(
    bar: const TopBar('Notifications'),
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(AppPage.side, 6, AppPage.side, MediaQuery.paddingOf(context).bottom + 24),
      child: switch (ref.watch(accountProvider.select((account) => account?.canSetNotificationPreferences))) {
        true => Loaded(
          ref.watch(notificationPreferencesProvider),
          waiting: const _Bones(),
          onRetry: () => ref.read(notificationPreferencesProvider.notifier).refresh(),
          builder: _Form.new,
        ),
        // A link can lead a customer here, who has no such settings.
        false => StageMessage(
          icon: LucideIcons.bell,
          title: 'Nothing to set here',
          text: 'Choosing what we email you about is for merchant accounts.',
          actions: [
            AppButton(
              'Go to my account',
              kind: ButtonKind.stage,
              onTap: () => Go.of(context).to(const AppDestination.account(), replace: true),
            ),
          ],
        ),
        null => const SizedBox.shrink(),
      },
    ),
  );
}

/// The words of an event. One the app does not know keeps the name the API gives it.
({LucideIcon icon, String title, String? note}) _wordsOf(PreferenceEvent event) => switch (event.event) {
  'wallet.low_balance' => (icon: LucideIcons.wallet, title: 'Low wallet balance', note: 'Below your alert amount'),
  'service.price_changed' => (
    icon: LucideIcons.tag,
    title: 'Price changes',
    note: 'A daily digest of the prices you pay',
  ),
  'deposit.approved' => (
    icon: LucideIcons.arrowDownLeft,
    title: 'Deposit approved',
    note: 'A top-up was added to your wallet',
  ),
  'invoice.paid' => (icon: LucideIcons.receipt, title: 'Invoice paid', note: 'One of your invoices was paid'),
  'order.completed' => (
    icon: LucideIcons.circleCheck,
    title: 'Order completed',
    note: 'An order finished successfully',
  ),
  'order.failed' => (icon: LucideIcons.circleX, title: 'Order failed', note: 'Rejected or not completed'),
  'broadcast.announcement' => (
    icon: LucideIcons.megaphone,
    title: 'Announcements',
    note: 'News and offers from our team',
  ),
  _ => (icon: LucideIcons.bell, title: event.label, note: null),
};

/// "100.00" for the field: at least two decimals, and more only where the amount has them.
String _textOf(Money? amount) => amount?.amount.replaceFirst(RegExp(r'0{1,2}$'), '') ?? '';

class _Form extends StatefulWidget {
  const _Form(this.saved);

  /// What the API keeps now.
  final NotificationPreferences saved;

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  late final _amount = TextEditingController(text: _textOf(widget.saved.lowBalanceThreshold));
  final _focus = FocusNode();

  // Taken from the app at the start: a save goes on when this page is closed.
  late final ProviderContainer _container;
  late final NoticeHostState _notices;

  /// The switches that moved and whose save is not over. Each one falls back to what is saved when its save fails.
  final Map<String, bool> _moved = {};

  /// The amount that waits to be sent or is on its way.
  String? _amountToSave;
  bool _sending = false;

  /// What was refused, each until its own next try: a save of something else does not take it away.
  Map<String, FieldFailure> _refusedEvents = const {};
  FieldFailure? _refusedAmount;
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    _container = ProviderScope.containerOf(context, listen: false);
    _notices = NoticeHost.of(context);
  }

  @override
  void didUpdateWidget(_Form old) {
    super.didUpdateWidget(old);
    // The answer to a switch can tell of an amount that was changed elsewhere. What is typed here stays.
    final before = _textOf(old.saved.lowBalanceThreshold);
    if (_amount.text == before) _amount.text = _textOf(widget.saved.lowBalanceThreshold);
  }

  @override
  void dispose() {
    _amount.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _amountDiffers =>
      checkThreshold(_amount.text) != null || thresholdOf(_amount.text) != widget.saved.lowBalanceThreshold;

  void _move(String event, bool on) {
    setState(() => _moved[event] = on);
    unawaited(_send());
  }

  void _saveAmount() {
    if (_amountDiffers) {
      setState(() => _amountToSave = _amount.text);
      unawaited(_send());
    } else {
      _focus.unfocus();
    }
  }

  /// One request at a time, because a second one is not taken: what changes while one is on its way goes with the next. It goes on
  /// after the page is closed, or what moved last would be lost.
  Future<void> _send() async {
    if (_sending) return;
    _sending = true;
    final account = _container.read(accountScopeOrNullProvider);
    // They keep the two controllers until everything is sent.
    final held = [
      _container.listen(notificationPreferencesProvider, (_, _) {}),
      _container.listen(saveNotificationPreferencesProvider, (_, _) {}),
    ];
    while ((_moved.isNotEmpty || _amountToSave != null) && _container.read(accountScopeOrNullProvider) == account) {
      if (_container.read(saveNotificationPreferencesProvider).isRunning) {
        await _othersDone();
      } else {
        await (_moved.isNotEmpty ? _sendSwitches() : _sendAmount());
      }
    }
    for (final hold in held) {
      hold.close();
    }
    _sending = false;
  }

  /// Waits for a save from before the page was closed and opened again.
  Future<void> _othersDone() async {
    final done = Completer<void>();
    final wait = _container.listen(saveNotificationPreferencesProvider, (_, state) {
      if (!state.isRunning && !done.isCompleted) done.complete();
    });
    await done.future;
    wait.close();
    // Whoever sent it reads the answer, and sends what it still has, first.
    await Future<void>.delayed(Duration.zero);
  }

  /// What is not given stays as it is saved, whatever is typed.
  Future<ActionState<NotificationPreferences>> _save({String? threshold, Map<String, bool> email = const {}}) async {
    final saved = _container.read(notificationPreferencesProvider).value;
    final saver = _container.read(saveNotificationPreferencesProvider.notifier)
      // With nothing to send the state stays, and must not tell of the save before.
      ..reset();
    await saver.save(threshold: threshold ?? _textOf(saved?.lowBalanceThreshold), email: email);
    return _container.read(saveNotificationPreferencesProvider);
  }

  Future<void> _sendSwitches() async {
    final sent = Map.of(_moved);
    final failure = (await _save(email: sent)).failure;
    final refused = _container.read(saveNotificationPreferencesProvider.notifier).eventFailures;
    final saved = {
      for (final event in _container.read(notificationPreferencesProvider).value?.events ?? const <PreferenceEvent>[])
        event.event: event.email,
    };
    _update(() {
      _moved.removeWhere((event, on) => sent[event] == on || saved[event] == on);
      _refusedEvents = refused;
    });
    if (failure == null) return;
    // A refused switch says why in its row.
    refused.isNotEmpty && mounted ? Haptics.refusal() : _tellProblem(failure);
  }

  Future<void> _sendAmount() async {
    final sent = _amountToSave;
    final state = await _save(threshold: sent);
    final refused = switch (state.failure) {
      ApiFailure(:final fields) ||
      ValidationFailure(:final fields) => fields.where((field) => field.field == 'lowBalanceThreshold').firstOrNull,
      _ => null,
    };
    _update(() {
      if (_amountToSave == sent) _amountToSave = null;
      _refusedAmount = refused;
      if (refused != null) _attempt++;
    });
    switch (state) {
      case ActionDone(:final value):
        // What was typed meanwhile is not saved, and stays.
        if (mounted && _amount.text == sent) {
          _amount.text = _textOf(value.lowBalanceThreshold);
          _focus.unfocus();
        }
        _notices.done('Notification settings saved');
      case ActionFailed() when refused != null && mounted:
        _focus.requestFocus();
      case ActionFailed(:final failure):
        _tellProblem(failure);
      case ActionIdle() || ActionRunning():
    }
  }

  void _update(VoidCallback change) => mounted ? setState(change) : change();

  void _tellProblem(Failure failure) {
    _notices.problem(mounted ? failureText(failure) : 'The last change to your notification settings was not saved.');
    Haptics.refusal();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Address(widget.saved.emailAddress),
        const SizedBox(height: 14),
        Surface(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const IconTile(LucideIcons.wallet, tone: Tone.warning, size: 42, iconSize: 21, round: false),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Low balance alert', style: AppType.subheading),
                        ExcludeSemantics(
                          child: Text(
                            'When my available balance falls below',
                            style: AppType.small.copyWith(color: colors.inkSoft),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ListenableBuilder(
                listenable: _amount,
                builder: (context, _) => _AmountField(
                  controller: _amount,
                  focus: _focus,
                  // Back at what is saved, nothing is refused.
                  failure: _amountDiffers ? _refusedAmount : null,
                  attempt: _attempt,
                  onSave: _saveAmount,
                  differs: _amountDiffers,
                  busy: _amountToSave != null,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const Padding(padding: EdgeInsets.symmetric(horizontal: 2), child: SectionTitle('What to send')),
        RowGroup(
          children: [
            for (final event in widget.saved.events)
              _EventRow(
                event,
                on: _moved[event.event] ?? event.email,
                failure: _refusedEvents[event.event],
                onChanged: (on) => _move(event.event, on),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'Sign-in emails (verification and password reset) are always sent.',
            style: AppType.small.copyWith(color: colors.inkFaint),
          ),
        ),
      ],
    );
  }
}

/// The address the emails go to. It cannot be changed here.
class _Address extends StatelessWidget {
  const _Address(this.address);

  final String address;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: context.lineOf(AppType.body),
            child: Center(child: AppIcon(LucideIcons.mail, size: 18, color: colors.inkFaint)),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text.rich(
              TextSpan(
                text: 'Notifications are sent to ',
                children: [
                  TextSpan(
                    text: address,
                    style: TextStyle(color: colors.ink, fontWeight: AppType.bodyStrong.fontWeight),
                  ),
                ],
              ),
              style: AppType.body.copyWith(color: colors.inkSoft),
            ),
          ),
        ],
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow(this.event, {required this.on, required this.failure, required this.onChanged});

  final PreferenceEvent event;
  final bool on;

  /// Why the API did not take the last change of this switch.
  final FieldFailure? failure;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final (:icon, :title, :note) = _wordsOf(event);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchRow(icon: icon, title: title, note: note, on: on, onChanged: onChanged),
        Remark(error: failure == null ? null : fieldText(failure!), padding: const EdgeInsets.fromLTRB(62, 0, 16, 12)),
      ],
    );
  }
}

/// The amount with its sign before it, larger than the text of a form. While it differs from what is saved, a button at its end
/// saves it.
class _AmountField extends StatelessWidget {
  const _AmountField({
    required this.controller,
    required this.focus,
    required this.failure,
    required this.attempt,
    required this.onSave,
    required this.differs,
    required this.busy,
  });

  final TextEditingController controller;
  final FocusNode focus;

  /// Why the amount was not taken.
  final FieldFailure? failure;
  final int attempt;
  final VoidCallback onSave;
  final bool differs;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = AppType.heading.tabular;
    final corners = BorderRadius.circular(14);
    final error = failure == null ? null : fieldText(failure!);
    final button = differs || busy ? AppButton('Save', kind: ButtonKind.text, busy: busy, onTap: onSave) : null;
    // A large amount needs the whole width for itself.
    final under = context.largeText;
    return Shake(
      signal: error == null ? null : (error, attempt),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            // The sign and the margins belong to the field.
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: focus.requestFocus,
            child: ListenableBuilder(
              listenable: focus,
              builder: (context, child) => Between(
                on: focus.hasFocus,
                duration: Motion.touch,
                builder: (context, focused, child) => Container(
                  constraints: const BoxConstraints(minHeight: 54),
                  padding: EdgeInsets.fromLTRB(16, 3, button == null || under ? 16 : 3, 3),
                  decoration: BoxDecoration(color: colors.over, borderRadius: corners),
                  foregroundDecoration: BoxDecoration(
                    borderRadius: corners,
                    border: Border.all(
                      color: error == null ? Color.lerp(colors.control, colors.primary, focused)! : colors.danger,
                      width: error == null ? 1 + focused : 2,
                    ),
                  ),
                  child: child,
                ),
                child: child,
              ),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Text(r'$', style: style.copyWith(color: colors.inkFaint)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Material(
                      type: MaterialType.transparency,
                      child: Semantics(
                        label: ['Alert me when my available balance falls below, in US dollars', ?error].join(', '),
                        child: TextField(
                          controller: controller,
                          focusNode: focus,
                          style: style.copyWith(color: colors.ink),
                          autocorrect: false,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          textInputAction: TextInputAction.done,
                          // A wrong amount keeps the keyboard; a saved one closes it.
                          onEditingComplete: onSave,
                          decoration: InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(vertical: 11),
                            hintText: 'Off',
                            hintStyle: style.copyWith(color: colors.inkFaint),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (!under) ?button,
                ],
              ),
            ),
          ),
          if (under) ?button,
          Remark(error: error, note: 'Leave empty to turn the alert off.', padding: const EdgeInsets.only(top: 8)),
        ],
      ),
    );
  }
}

/// The shapes of the page while it is read.
class _Bones extends StatelessWidget {
  const _Bones();

  @override
  Widget build(BuildContext context) => const Breathing(
    label: 'Loading your notification settings',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: EdgeInsets.fromLTRB(29, 5, 0, 5), child: Bone(width: 170, height: 12)),
        Padding(padding: EdgeInsets.fromLTRB(29, 5, 0, 5), child: Bone(width: 210, height: 12)),
        SizedBox(height: 14),
        Surface(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Bone(width: 42, height: 42, radius: 13),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 9,
                      children: [Bone(width: 140, height: 13), Bone(width: 190)],
                    ),
                  ),
                ],
              ),
              SizedBox(height: 14),
              Bone(height: 54, radius: 14),
              Padding(padding: EdgeInsets.fromLTRB(0, 12, 0, 4), child: Bone(width: 180)),
            ],
          ),
        ),
        SizedBox(height: 14),
        Padding(padding: EdgeInsets.fromLTRB(2, 15, 0, 15), child: Bone(width: 110, height: 14)),
        RowBones(count: 7, switches: true),
      ],
    ),
  );
}

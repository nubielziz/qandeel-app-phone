import 'dart:async';

import 'package:imei_hub/app/ui/gallery/demo.dart';
import 'package:imei_hub/app/ui/gallery/part_demos.dart';
import 'package:imei_hub/app/ui/gallery/samples.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/drawn_icon.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/new_row.dart';
import 'package:imei_hub/app/ui/motion/pop_in.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/motion/rolling_text.dart';
import 'package:imei_hub/app/ui/motion/seen.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/orbit/pay_handover.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/cards.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/imei_boxes.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/shares_bar.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/steps.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/parts/voice_wave.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:material_ui/material_ui.dart';

void _nothing() {}

/// The ring on an order that moves on, is completed or is refused.
class RingMotionPage extends StatelessWidget {
  const RingMotionPage({super.key});

  @override
  Widget build(BuildContext context) => DemoPage('Ring', [
    Demo('An order moves on', note: 'Tap the stages, also while the ball travels', builder: (_, _) => const _Stages()),
    Demo(
      'Completed',
      note: 'The ring closes, the light swells once, the check draws itself, the result rises',
      replays: true,
      builder: (_, _) => const OrderNews(stage: OrbitStage.completed),
    ),
    Demo(
      'Rejected',
      note: 'The ring closes and fades to grey, then the refund rises',
      replays: true,
      builder: (_, _) => const OrderNews(stage: OrbitStage.rejected),
    ),
    Demo(
      'Waiting',
      builder: (_, _) => Stage(
        radius: BorderRadius.circular(22),
        edge: false,
        padding: const EdgeInsets.all(24),
        child: const Center(child: OrbitSpinner(size: 64, track: AppColors.stageTrack)),
      ),
    ),
  ]);
}

class _Stages extends StatefulWidget {
  const _Stages();

  @override
  State<_Stages> createState() => _StagesState();
}

class _StagesState extends State<_Stages> {
  OrbitStage _stage = OrbitStage.pending;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Stage(
        radius: BorderRadius.circular(22),
        edge: false,
        padding: const EdgeInsets.all(12),
        child: Center(
          child: OrderOrbit(size: 214, stage: _stage, from: 0, child: Samples.atT),
        ),
      ),
      const SizedBox(height: 10),
      ConnectedButtons(
        label: 'Stage',
        choices: const [
          Choice(OrbitStage.pending, 'Pending'),
          Choice(OrbitStage.paid, 'Paid'),
          Choice(OrbitStage.processing, 'Processing'),
          Choice(OrbitStage.completed, 'Done'),
        ],
        value: _stage,
        onChanged: (stage) => setState(() => _stage = stage),
      ),
    ],
  );
}

/// What a person sees when the order on screen is over: the ring first, then the result or the refund.
class OrderNews extends StatefulWidget {
  const OrderNews({required this.stage, super.key});

  final OrbitStage stage;

  @override
  State<OrderNews> createState() => _OrderNewsState();
}

class _OrderNewsState extends State<OrderNews> {
  bool _told = false;

  @override
  Widget build(BuildContext context) {
    final done = widget.stage == OrbitStage.completed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stage(
          radius: BorderRadius.circular(22),
          edge: false,
          padding: const EdgeInsets.all(16),
          child: Center(
            child: OrderOrbit(
              size: 138,
              stage: widget.stage,
              from: OrbitStage.processing.travelled,
              mark: true,
              onOver: () => setState(() => _told = true),
              child: Samples.apple,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Surface(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            children: [
              for (final (index, row) in (done ? _result : _refund).indexed)
                RiseIn(play: _told, order: 2 * index, child: row),
            ],
          ),
        ),
      ],
    );
  }

  static const _result = [
    ValueRow('Model', 'iPhone 15 Pro'),
    ValueRow('Find My iPhone', 'Off', tone: Tone.success, icon: LucideIcons.circleCheck),
    ValueRow('SIM lock', 'Unlocked', tone: Tone.success, icon: LucideIcons.circleCheck),
  ];
  static const _refund = [ValueRow('Refunded to your wallet', r'+$20.55', tone: Tone.success)];
}

/// The answers to a finger.
class TouchMotionPage extends StatefulWidget {
  const TouchMotionPage({super.key});

  @override
  State<TouchMotionPage> createState() => _TouchMotionPageState();
}

class _TouchMotionPageState extends State<TouchMotionPage> {
  final _password = TextEditingController();
  int _filter = 0;
  bool _on = true;
  bool _checked = false;
  int _balance = 0;
  int _attempt = 0;
  bool _busy = false;
  Timer? _work;

  /// Finished texts, as `formatMoney` makes them.
  static const _balances = [r'$3,193.85', r'$3,150.55', r'$3,650.55', r'$12,650.55'];

  @override
  void dispose() {
    _work?.cancel();
    _password.dispose();
    super.dispose();
  }

  void _send() {
    setState(() => _busy = true);
    _work = Timer(const Duration(seconds: 2), () => setState(() => _busy = false));
  }

  @override
  Widget build(BuildContext context) => DemoPage('Touch', [
    Demo(
      'Buttons',
      note: 'Shrinks under the finger; the label becomes a small ring while a request runs',
      builder: (_, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppButton(r'Pay $9.80', onTap: _send, busy: _busy, icon: LucideIcons.fingerprintPattern),
          const SizedBox(height: 10),
          const AppButton('Email me a sign-in link', onTap: _nothing, kind: ButtonKind.outline),
        ],
      ),
    ),
    Demo('Cards', builder: (_, _) => const SampleServices()),
    Demo(
      'Connected buttons',
      builder: (_, _) => ConnectedButtons(
        label: 'Orders',
        choices: const [Choice(0, 'All'), Choice(1, 'Processing'), Choice(2, 'Completed')],
        value: _filter,
        onChanged: (value) => setState(() => _filter = value),
      ),
    ),
    Demo(
      'Switch and checkbox',
      builder: (_, _) => RowGroup(
        children: [
          SwitchRow(
            icon: LucideIcons.bell,
            title: 'Order updates',
            on: _on,
            onChanged: (on) => setState(() => _on = on),
          ),
          CheckRow(
            sentence: const TextSpan(text: 'I have read the terms.'),
            on: _checked,
            onChanged: (on) => setState(() => _checked = on),
          ),
        ],
      ),
    ),
    Demo(
      'Balance',
      note: 'The digits roll only when the amount changes',
      builder: (_, _) => Stage(
        radius: BorderRadius.circular(22),
        edge: false,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RollingText(
              _balances[_balance % _balances.length],
              style: AppType.balance.copyWith(color: AppColors.onStage),
            ),
            const SizedBox(height: 14),
            AppButton(
              'Change the balance',
              small: true,
              kind: ButtonKind.stageQuiet,
              onTap: () => setState(() => _balance++),
            ),
          ],
        ),
      ),
    ),
    Demo(
      'A wrong field',
      note: 'The message opens, the field shakes once',
      builder: (_, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppField(
            controller: _password,
            label: 'Password',
            icon: LucideIcons.lockKeyhole,
            secret: true,
            error: _attempt.isOdd ? 'Email or password is not correct.' : null,
          ),
          const SizedBox(height: 12),
          AppButton(
            _attempt.isOdd ? 'Clear the message' : 'Send a wrong password',
            kind: ButtonKind.outline,
            onTap: () => setState(() => _attempt++),
          ),
        ],
      ),
    ),
    Demo(
      'Bottom sheet',
      note: 'Drag it, let it go, throw it down',
      builder: (context, _) => AppButton('Open a sheet', kind: ButtonKind.outline, onTap: () => _open(context)),
    ),
    Demo(
      'Notice',
      builder: (context, _) => AppButton(
        'Show a notice',
        kind: ButtonKind.outline,
        onTap: () => NoticeHost.of(context).done('Profile updated'),
      ),
    ),
  ]);

  static void _open(BuildContext context) => unawaited(
    showSheet<void>(
      context,
      label: 'Sign out',
      builder: (context) => SheetMessage(
        title: 'Sign out?',
        text: 'Your orders stay in your account.',
        actions: [
          AppButton('Sign out', kind: ButtonKind.danger, onTap: () => Navigator.pop(context)),
          AppButton('Stay signed in', kind: ButtonKind.outline, onTap: () => Navigator.pop(context)),
        ],
      ),
    ),
  );
}

/// Content that arrives: lists, loading and notifications.
class ArrivalMotionPage extends StatelessWidget {
  const ArrivalMotionPage({super.key});

  @override
  Widget build(BuildContext context) => DemoPage('Lists and loading', [
    Demo(
      'A list opens',
      note: 'Eight cards at most rise, 30 ms apart; the next page only fades in',
      replays: true,
      builder: (_, _) => const _List(),
    ),
    Demo(
      'Loading',
      note: 'The grey shapes come after 200 ms and fade into cards of the same size',
      replays: true,
      builder: (_, _) => const _Loading(Duration(seconds: 2)),
    ),
    Demo(
      'A fast answer',
      note: 'Ready after 150 ms: no grey shapes at all',
      replays: true,
      builder: (_, _) => const _Loading(Duration(milliseconds: 150)),
    ),
    Demo(
      'A live notification',
      note: 'The row slides in and the bell swings once',
      builder: (_, _) => const _Notifications(),
    ),
  ]);
}

class _List extends StatefulWidget {
  const _List();

  @override
  State<_List> createState() => _ListState();
}

class _ListState extends State<_List> {
  int _count = 4;

  @override
  Widget build(BuildContext context) => Arrivals(
    count: _count,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < _count; index++)
          Padding(
            key: ValueKey(index),
            padding: const EdgeInsets.only(bottom: 8),
            child: Arrival(
              index: index,
              child: Surface(
                clips: true,
                child: LinkRow(icon: LucideIcons.receipt, title: 'Invoice ${index + 1}', note: 'Paid', onTap: _nothing),
              ),
            ),
          ),
        AppButton('Load the next page', kind: ButtonKind.text, onTap: () => setState(() => _count += 3)),
      ],
    ),
  );
}

class _Loading extends StatefulWidget {
  const _Loading(this.answer);

  final Duration answer;

  @override
  State<_Loading> createState() => _LoadingState();
}

class _LoadingState extends State<_Loading> {
  late final Timer _timer = Timer(widget.answer, () => setState(() => _ready = true));
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LoadingSwap(
    ready: _ready,
    waiting: const Breathing(label: 'Loading services', child: ServiceRow([ServiceCardBones(), ServiceCardBones()])),
    child: const SampleServices(),
  );
}

class _Notifications extends StatefulWidget {
  const _Notifications();

  @override
  State<_Notifications> createState() => _NotificationsState();
}

class _NotificationsState extends State<_Notifications> {
  int _count = 2;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: AppButton('Send a notification', kind: ButtonKind.outline, onTap: () => setState(() => _count++)),
          ),
          const SizedBox(width: 8),
          BellButton(unread: _count, news: _count, onTap: _nothing),
        ],
      ),
      const SizedBox(height: 10),
      Surface(
        clips: true,
        child: Column(
          children: [
            for (var number = _count; number > 0; number--)
              NewRow(
                key: ValueKey(number),
                isNew: number > 2,
                child: LinkRow(
                  icon: LucideIcons.badgeCheck,
                  title: 'Order #${2478 + number} is completed',
                  note: 'Your result is ready',
                  onTap: _nothing,
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

/// A list that is pulled down to read it again.
class RefreshPage extends StatelessWidget {
  const RefreshPage({super.key});

  @override
  Widget build(BuildContext context) => AppPage(
    bar: const TopBar('Pull to refresh'),
    child: PullToRefresh(
      onRefresh: () => Future<void>.delayed(const Duration(seconds: 2)),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppPage.side),
        children: const [
          RowGroup(
            children: [
              LinkRow(
                icon: LucideIcons.shoppingCart,
                title: 'Order charge',
                note: 'Order #2482',
                endText: r'−$43.30',
                onTap: _nothing,
              ),
              LinkRow(
                icon: LucideIcons.shoppingCart,
                title: 'Order charge',
                note: 'Order #2481',
                endText: r'−$9.80',
                onTap: _nothing,
              ),
              LinkRow(
                icon: LucideIcons.rotateCcw,
                title: 'Order refund',
                note: 'Order #2478',
                endText: r'+$20.55',
                onTap: _nothing,
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// The two steps of a payment: the button, and the page it turns into.
class PayPage extends StatefulWidget {
  const PayPage({super.key});

  @override
  State<PayPage> createState() => _PayPageState();
}

class _PayPageState extends State<PayPage> {
  final _button = GlobalKey<HandoverSourceState>();
  bool _busy = false;
  Timer? _work;

  @override
  void dispose() {
    _work?.cancel();
    super.dispose();
  }

  void _pay() {
    setState(() => _busy = true);
    _work = Timer(const Duration(milliseconds: 1200), () => unawaited(_open()));
  }

  Future<void> _open() async {
    final from = _button.currentState?.leave();
    await Navigator.push<void>(context, PayHandover.route((_) => PlacedPage(from: from)));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AppPage(
    bar: const TopBar('Review'),
    bottom: BottomBar(
      child: HandoverSource(
        key: _button,
        child: AppButton(r'Pay $9.80', onTap: _pay, busy: _busy, icon: LucideIcons.fingerprintPattern),
      ),
    ),
    child: const SingleChildScrollView(
      padding: EdgeInsets.all(AppPage.side),
      child: Surface(padding: EdgeInsets.all(14), child: ImeiBoxes(Samples.imei)),
    ),
  );
}

class PlacedPage extends StatelessWidget {
  const PlacedPage({super.key, this.from});

  final Rect? from;

  @override
  Widget build(BuildContext context) => PayHandover(
    from: from,
    builder: (context, ringKey, {required landed}) => AppPage(
      color: context.colors.stage,
      overDark: true,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
          child: Column(
            children: [
              OrderOrbit(key: ringKey, size: 214, stage: OrbitStage.paid, from: 0, play: landed, child: Samples.atT),
              const SizedBox(height: 20),
              RiseIn(
                play: landed,
                child: const Text('Order placed', style: AppType.largeTitle),
              ),
              const SizedBox(height: 28),
              RiseIn(
                play: landed,
                order: 3,
                child: const StepList(onStage: true, [
                  OrderStep('Service chosen', state: StepPhase.done, end: '10:41'),
                  OrderStep('Payment confirmed', state: StepPhase.done, end: '10:42'),
                  OrderStep('In progress', state: StepPhase.now, end: 'Now'),
                  OrderStep('Result', state: StepPhase.next),
                ]),
              ),
              const SizedBox(height: 28),
              RiseIn(
                play: landed,
                order: 6,
                child: AppButton('Done', kind: ButtonKind.stage, onTap: () => Navigator.pop(context)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A service page as far as the flight of its picture needs one.
class FlightPage extends StatelessWidget {
  const FlightPage({super.key});

  @override
  Widget build(BuildContext context) => DemoPage('Page and picture', [
    Demo(
      'From a card to its page',
      note: 'Tap a card, then swipe back',
      builder: (context, _) => SampleServices(
        heroes: true,
        onTap: () =>
            unawaited(Navigator.push<void>(context, MaterialPageRoute(builder: (_) => const _SampleServicePage()))),
      ),
    ),
  ]);
}

class _SampleServicePage extends StatelessWidget {
  const _SampleServicePage();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AppPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              Hero(
                tag: 'sample-service',
                child: Container(
                  height: 260,
                  width: double.infinity,
                  alignment: Alignment.center,
                  color: colors.pictureCentre,
                  child: FractionallySizedBox(widthFactor: 0.62, heightFactor: 0.56, child: Samples.atT),
                ),
              ),
              const AfterFlight(child: TopBar('')),
            ],
          ),
          const AfterFlight(
            child: Padding(
              padding: EdgeInsets.all(AppPage.side),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('USA AT&T - iPhone / Generic - Unlock Service', style: AppType.title),
                  SizedBox(height: 8),
                  Text('Delivered within 2 days', style: AppType.body),
                  SizedBox(height: 16),
                  Text(r'$9.80', style: AppType.price),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// What draws itself once: the answer of an icon, a typed digit, how a whole is divided, the way of an order, a spoken order.
class DrawnMotionPage extends StatelessWidget {
  const DrawnMotionPage({super.key});

  @override
  Widget build(BuildContext context) => DemoPage('Drawn once', [
    Demo('An icon that answers', note: 'Tap them: the new icon draws itself', builder: (_, _) => const _Answers()),
    Demo(
      'Digits',
      note: 'A pasted code fills its boxes one after another',
      replays: true,
      builder: (_, _) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final (index, digit) in const ['4', '8', '2', '0', '1', '5'].indexed)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: PopIn(
                order: index,
                child: Text(digit, style: AppType.title.tabular),
              ),
            ),
        ],
      ),
    ),
    Demo(
      'Shares',
      note: 'The bar is uncovered from its start when most of it is seen',
      replays: true,
      builder: (context, _) => Stage(
        radius: BorderRadius.circular(22),
        edge: false,
        padding: const EdgeInsets.all(20),
        child: SharesBar([
          (119, AppColors.markDone),
          (12, AppColors.gold),
          (4, context.colors.stageInkSoft),
          (6, AppColors.markRefused),
        ]),
      ),
    ),
    Demo(
      'The way of an order',
      note: 'The lines fill down to the last step that was reached',
      replays: true,
      builder: (_, _) => Stage(
        radius: BorderRadius.circular(22),
        edge: false,
        padding: const EdgeInsets.all(20),
        child: const StepList([
          OrderStep('Service chosen', state: StepPhase.done, end: '10:41'),
          OrderStep('Payment confirmed', state: StepPhase.done, end: '10:42'),
          OrderStep('Processing', state: StepPhase.now, end: 'Now'),
          OrderStep('Delivered', state: StepPhase.next, end: 'Next'),
        ], onStage: true),
      ),
    ),
    Demo(
      'A spoken order',
      note: 'The bars turn gold as the voice is heard',
      replays: true,
      builder: (_, _) => Stage(
        radius: BorderRadius.circular(22),
        edge: false,
        padding: const EdgeInsets.all(20),
        child: PlayOnce(duration: Motion.story, builder: (_, way) => VoiceWave(way)),
      ),
    ),
  ]);
}

class _Answers extends StatefulWidget {
  const _Answers();

  @override
  State<_Answers> createState() => _AnswersState();
}

class _AnswersState extends State<_Answers> {
  bool _shown = false;
  bool _chosen = false;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    spacing: 24,
    children: [
      Pressable(
        label: _shown ? 'Hide' : 'Show',
        onTap: () => setState(() => _shown = !_shown),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: DrawnIcon(_shown ? LucideIcons.eyeOff : LucideIcons.eye, first: false, size: 32),
        ),
      ),
      Pressable(
        label: 'Choose',
        onTap: () => setState(() => _chosen = !_chosen),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: DrawnIcon(LucideIcons.wallet, first: false, size: 32, chosen: _chosen),
        ),
      ),
    ],
  );
}

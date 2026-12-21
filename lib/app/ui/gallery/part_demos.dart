import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/gallery/demo.dart';
import 'package:imei_hub/app/ui/gallery/samples.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/cards.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/imei_boxes.dart';
import 'package:imei_hub/app/ui/parts/keypad.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/steps.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

void _nothing() {}

/// Buttons, badges, fields and everything one chooses with.
class ControlsPage extends StatefulWidget {
  const ControlsPage({super.key});

  @override
  State<ControlsPage> createState() => _ControlsPageState();
}

class _ControlsPageState extends State<ControlsPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _wrong = TextEditingController(text: 'name@example');
  int _filter = 0;
  String _type = 'imei';
  bool _fingerprint = true;
  bool _hidden = false;
  bool _terms = true;
  int _method = 0;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _wrong.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DemoPage('Buttons and fields', [
    Demo(
      'Buttons',
      builder: (_, _) => const _Stack([
        AppButton(r'Pay $0.47', onTap: _nothing, icon: LucideIcons.fingerprintPattern),
        AppButton('Email me a sign-in link', onTap: _nothing, icon: LucideIcons.mail, kind: ButtonKind.outline),
        AppButton('Sign out', onTap: _nothing, icon: LucideIcons.logOut, kind: ButtonKind.danger),
        AppButton('Not now', onTap: _nothing, kind: ButtonKind.text),
        AppButton('Verify and sign in', onTap: null),
      ]),
    ),
    Demo(
      'Buttons on the stage',
      builder: (_, _) => Stage(
        radius: BorderRadius.circular(22),
        padding: const EdgeInsets.all(16),
        glowHeight: 110,
        edge: false,
        child: const _Stack([
          AppButton('Add funds', onTap: _nothing, icon: LucideIcons.plus, kind: ButtonKind.stage),
          AppButton('Invoices', onTap: _nothing, icon: LucideIcons.receipt, kind: ButtonKind.stageQuiet),
        ]),
      ),
    ),
    Demo(
      'Order badges',
      builder: (_, _) => const Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          StateBadge.pending(),
          StateBadge.processing(),
          StateBadge.completed(),
          StateBadge.rejected(),
          StateBadge('Paid', tone: Tone.success),
          StateBadge('New', tone: Tone.accent),
        ],
      ),
    ),
    Demo(
      'Fields',
      builder: (_, _) => _Stack(gap: 16, [
        AppField(controller: _email, label: 'Email address', hint: 'name@example.com', icon: LucideIcons.mail),
        AppField(
          controller: _password,
          label: 'Password',
          hint: 'Enter your password',
          icon: LucideIcons.lockKeyhole,
          secret: true,
        ),
        AppField(
          controller: _wrong,
          label: 'Email address',
          icon: LucideIcons.mail,
          error: 'Enter a valid email address.',
        ),
      ]),
    ),
    Demo(
      'Connected buttons',
      builder: (_, _) => _Stack([
        ConnectedButtons(
          label: 'Invoices',
          choices: const [Choice(0, 'All'), Choice(1, 'Unpaid'), Choice(2, 'Paid')],
          value: _filter,
          onChanged: (value) => setState(() => _filter = value),
        ),
        ConnectedButtons(
          label: 'Service type',
          choices: const [
            Choice('imei', 'IMEI', icon: LucideIcons.smartphone),
            Choice('server', 'Server', icon: LucideIcons.server),
            Choice('remote', 'Remote', icon: LucideIcons.cable),
          ],
          value: _type,
          onChanged: (value) => setState(() => _type = value),
        ),
      ]),
    ),
    Demo(
      'Switches',
      builder: (_, _) => RowGroup(
        children: [
          SwitchRow(
            icon: LucideIcons.fingerprintPattern,
            title: 'Unlock with fingerprint',
            note: 'Or your screen lock',
            on: _fingerprint,
            onChanged: (on) => setState(() => _fingerprint = on),
          ),
          SwitchRow(
            icon: LucideIcons.eyeOff,
            title: 'Hide my balance',
            note: 'Shown when you tap it',
            on: _hidden,
            onChanged: (on) => setState(() => _hidden = on),
          ),
        ],
      ),
    ),
    Demo(
      'Choices',
      builder: (_, _) => RowGroup(
        children: [
          RadioRow(title: 'Wallet', note: r'$3,193.85', on: _method == 0, onTap: () => setState(() => _method = 0)),
          RadioRow(title: 'Card', on: _method == 1, onTap: () => setState(() => _method = 1)),
          CheckRow(
            label: const Text('I have read the terms.'),
            on: _terms,
            onChanged: (on) => setState(() => _terms = on),
          ),
        ],
      ),
    ),
    Demo(
      'Number pad',
      builder: (_, _) => Keypad(onDigit: (_) {}, onDelete: _nothing, onPoint: _nothing),
    ),
  ]);
}

/// Cards, rows and the ring in its sizes.
class CardsPage extends StatelessWidget {
  const CardsPage({super.key});

  @override
  Widget build(BuildContext context) => DemoPage('Cards and rows', [
    Demo('Service card', builder: (_, _) => const SampleServices()),
    Demo(
      'Running order',
      builder: (_, _) => _Stack([
        RunningOrderCard(
          stage: OrbitStage.processing,
          status: 'Processing',
          title: 'USA AT&T, iPhone unlock',
          note: 'Delivered within 2 days',
          picture: Samples.atT,
          onTap: _nothing,
        ),
        Stage(
          radius: Stage.headCorners,
          padding: const EdgeInsets.all(16),
          glowHeight: 210,
          glowStrength: 0.42,
          child: RunningOrderCard(
            large: true,
            stage: OrbitStage.pending,
            status: 'Pending',
            title: 'Griffin-Unlocker Create New Account 12 Months',
            note: 'Delivered within 5 min',
            picture: Samples.griffin,
            fills: true,
            onTap: _nothing,
          ),
        ),
      ]),
    ),
    Demo(
      'IMEI',
      builder: (_, _) => const Surface(padding: EdgeInsets.fromLTRB(12, 14, 12, 12), child: ImeiBoxes(Samples.imei)),
    ),
    Demo(
      'Rows',
      builder: (_, _) => const RowGroup(
        children: [
          LinkRow(
            icon: LucideIcons.shieldCheck,
            title: 'Security',
            note: 'Two-step verification is on',
            onTap: _nothing,
          ),
          LinkRow(icon: LucideIcons.receipt, title: 'Invoices', endText: '3 unpaid', onTap: _nothing),
        ],
      ),
    ),
    Demo(
      'Result of an order',
      builder: (_, _) => const Surface(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(
          children: [
            ValueRow('Model', 'iPhone 15 Pro'),
            ValueRow('Find My iPhone', 'Off', tone: Tone.success, icon: LucideIcons.circleCheck),
            ValueRow('SIM lock', 'Locked', tone: Tone.danger, icon: LucideIcons.lock),
          ],
        ),
      ),
    ),
    Demo(
      'Steps of an order',
      builder: (_, _) => _Stack([
        const Surface(padding: EdgeInsets.all(16), child: StepList(_steps)),
        Stage(
          radius: BorderRadius.circular(22),
          padding: const EdgeInsets.all(20),
          edge: false,
          child: const StepList(_steps, onStage: true),
        ),
      ]),
    ),
    Demo(
      'Loading',
      builder: (_, _) => const Breathing(
        label: 'Loading',
        child: _Stack([
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: ServiceCardBones()),
              SizedBox(width: 10),
              Expanded(child: ServiceCardBones()),
            ],
          ),
          RowBones(count: 2),
        ]),
      ),
    ),
  ]);

  static const _steps = [
    OrderStep('Service chosen', state: StepPhase.done, end: '10:41'),
    OrderStep('Payment confirmed', state: StepPhase.done, end: '10:42'),
    OrderStep('In progress', state: StepPhase.now, end: 'Now'),
    OrderStep('Result', state: StepPhase.next),
  ];
}

/// The two service cards of the kit.
class SampleServices extends StatelessWidget {
  const SampleServices({super.key, this.onTap = _nothing, this.heroes = false});

  final VoidCallback onTap;
  final bool heroes;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: ServiceCard(
          name: 'Griffin-Unlocker Create New Account 12 Months',
          time: '5 min',
          price: r'$43.30',
          picture: Samples.griffin,
          fills: true,
          onTap: onTap,
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: ServiceCard(
          name: 'USA AT&T - iPhone / Generic - Unlock Service [Account2 Locked / IMEI2 Unlock]',
          time: '2 days',
          price: r'$9.80',
          picture: Samples.atT,
          heroTag: heroes ? 'sample-service' : null,
          onTap: onTap,
        ),
      ),
    ],
  );
}

/// Bars, messages and empty places.
class MessagesPage extends StatelessWidget {
  const MessagesPage({super.key});

  @override
  Widget build(BuildContext context) => DemoPage('Bars and messages', [
    Demo(
      'Top bar',
      builder: (context, _) => Surface(
        child: MediaQuery.removePadding(
          context: context,
          removeTop: true,
          child: TopBar(
            'Order #2481',
            onBack: _nothing,
            actions: [
              const AppIconButton(LucideIcons.share2, label: 'Share', onTap: _nothing),
              const BellButton(unread: 3, onTap: _nothing),
            ],
          ),
        ),
      ),
    ),
    Demo(
      'Navigation',
      builder: (context, _) => SizedBox(
        height: 124,
        child: OverflowBox(maxWidth: MediaQuery.sizeOf(context).width, child: const _Navigation()),
      ),
    ),
    Demo('Notice', builder: (_, _) => const Notice('Profile updated')),
    Demo(
      'Offline',
      builder: (_, _) => const OfflineBanner(note: 'Prices from 10:43', onRetry: _nothing),
    ),
    Demo(
      'Nothing here yet',
      builder: (_, _) => const StageMessage(
        icon: LucideIcons.scanLine,
        title: 'No orders yet',
        text: 'Scan a device or pick a service. You follow the order here until its result is in.',
        actions: [
          AppButton('Scan an IMEI', onTap: _nothing, icon: LucideIcons.scanLine, kind: ButtonKind.stage),
          AppButton('Browse services', onTap: _nothing, kind: ButtonKind.stageQuiet),
        ],
      ),
    ),
    Demo(
      'Bottom bar',
      builder: (_, _) => const BottomBar(
        child: AppButton(r'Pay $9.80', onTap: _nothing, icon: LucideIcons.fingerprintPattern),
      ),
    ),
  ]);
}

class _Navigation extends StatefulWidget {
  const _Navigation();

  @override
  State<_Navigation> createState() => _NavigationState();
}

class _NavigationState extends State<_Navigation> {
  AppTab _tab = AppTab.home;

  @override
  Widget build(BuildContext context) =>
      AppNavigationBar(tab: _tab, onTab: (tab) => setState(() => _tab = tab), onScan: _nothing, runningOrders: 2);
}

/// The ring in its stages and sizes, the type and the icons.
class LookPage extends StatelessWidget {
  const LookPage({super.key});

  @override
  Widget build(BuildContext context) => DemoPage('Ring, type and icons', [
    Demo(
      'Stages of the ring',
      builder: (_, _) => Stage(
        radius: BorderRadius.circular(22),
        edge: false,
        padding: const EdgeInsets.all(16),
        child: Wrap(
          alignment: WrapAlignment.spaceAround,
          spacing: 12,
          runSpacing: 20,
          children: [
            for (final stage in OrbitStage.values)
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OrderOrbit(size: 138, stage: stage, mark: true, child: Samples.atT),
                  const SizedBox(height: 4),
                  Text(
                    '${stage.name[0].toUpperCase()}${stage.name.substring(1)}',
                    style: AppType.captionStrong.copyWith(color: context.colors.stageInkSoft),
                  ),
                ],
              ),
            const SizedBox(
              width: 138,
              child: Column(
                children: [
                  SizedBox(height: 138, child: Center(child: OrbitSpinner(size: 64))),
                  Text('Waiting', style: AppType.captionStrong),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
    Demo(
      'Type',
      builder: (_, _) => const _Stack(gap: 8, [
        Text(r'$3,193.85', style: AppType.balance),
        Text('Premium IMEI checks', style: AppType.welcome),
        Text('Services', style: AppType.tabTitle),
        Text('No orders yet', style: AppType.title),
        Text('Order #2481', style: AppType.heading),
        Text('Running now', style: AppType.subheading),
        Text('Choose a service, pay securely and follow your order.', style: AppType.body),
        Text('Two-step verification is on', style: AppType.small),
        Text('Delivered within 2 days', style: AppType.caption),
      ]),
    ),
    Demo(
      'Icons',
      builder: (_, _) => Wrap(
        spacing: 16,
        runSpacing: 16,
        children: [for (final icon in LucideIcons.all) AppIcon(icon, label: icon.name)],
      ),
    ),
  ]);
}

class _Stack extends StatelessWidget {
  const _Stack(this.children, {this.gap = 10});

  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (index, child) in children.indexed) ...[if (index > 0) SizedBox(height: gap), child],
    ],
  );
}

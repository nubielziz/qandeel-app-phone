import 'dart:async';

import 'package:flutter/scheduler.dart' show timeDilation;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/gallery/motion_demos.dart';
import 'package:imei_hub/app/ui/gallery/part_demos.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/launch/launch_page.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/navigation/shell.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/app/ui/theme/theme_choice.dart';
import 'package:imei_hub/features/session/presentation/welcome_page.dart';
import 'package:material_ui/material_ui.dart';

/// How the gallery shows its parts, beside the theme.
final class _Look extends Notifier<({double text, bool still, bool slow})> {
  @override
  ({double text, bool still, bool slow}) build() => (text: 1, still: false, slow: false);

  void text(double text) => state = (text: text, still: state.still, slow: state.slow);

  void still({required bool on}) => state = (text: state.text, still: on, slow: state.slow);

  void slow({required bool on}) {
    timeDilation = on ? 5 : 1;
    state = (text: state.text, still: state.still, slow: on);
  }
}

final _lookProvider = NotifierProvider<_Look, ({double text, bool still, bool slow})>(_Look.new);

/// Every shared part and every motion of the app, to look at before the screens are built from them.
class GalleryApp extends ConsumerWidget {
  const GalleryApp({super.key, this.home = const _Contents()});

  final Widget home;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ref.watch(_lookProvider);
    return MaterialApp(
      title: 'IMEI-HUB gallery',
      debugShowCheckedModeBanner: false,
      theme: appTheme(Brightness.light),
      darkTheme: appTheme(Brightness.dark),
      themeMode: ref.watch(themeChoiceProvider),
      themeAnimationDuration: Motion.change,
      themeAnimationCurve: Motion.changeCurve,
      builder: (context, child) {
        final view = MediaQuery.of(context);
        return MediaQuery(
          data: view.copyWith(
            textScaler: look.text == 1 ? view.textScaler : TextScaler.linear(look.text),
            disableAnimations: look.still || view.disableAnimations,
          ),
          child: NoticeHost(child: child!),
        );
      },
      home: home,
    );
  }
}

class _Contents extends ConsumerWidget {
  const _Contents();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ref.watch(_lookProvider);
    final change = ref.read(_lookProvider.notifier);
    Widget entry(LucideIcon icon, String title, String note, WidgetBuilder page) => LinkRow(
      icon: icon,
      title: title,
      note: note,
      onTap: () => unawaited(Navigator.push<void>(context, MaterialPageRoute(builder: page))),
    );
    return AppPage(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(0, 0, 0, 24 + MediaQuery.viewPaddingOf(context).bottom),
        child: Column(
          children: [
            const TabHeader('Gallery'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppPage.side),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 8),
                  ConnectedButtons(
                    label: 'Theme',
                    choices: const [
                      Choice(ThemeMode.system, 'Phone', icon: LucideIcons.smartphone),
                      Choice(ThemeMode.light, 'Light', icon: LucideIcons.sun),
                      Choice(ThemeMode.dark, 'Dark', icon: LucideIcons.moon),
                    ],
                    value: ref.watch(themeChoiceProvider),
                    onChanged: ref.read(themeChoiceProvider.notifier).choose,
                  ),
                  const SizedBox(height: 10),
                  ConnectedButtons(
                    label: 'Text size',
                    choices: const [Choice(1, 'Text 1.0'), Choice(1.3, '1.3'), Choice(2, '2.0')],
                    value: look.text,
                    onChanged: (size) => change.text(size.toDouble()),
                  ),
                  const SizedBox(height: 14),
                  RowGroup(
                    children: [
                      SwitchRow(
                        title: 'Five times slower',
                        on: look.slow,
                        onChanged: (on) => change.slow(on: on),
                      ),
                      SwitchRow(
                        title: 'Remove animations',
                        on: look.still,
                        onChanged: (on) => change.still(on: on),
                      ),
                    ],
                  ),
                  const SectionTitle('Motion'),
                  RowGroup(
                    children: [
                      entry(LucideIcons.play, 'Cold start', 'Logo, ring, words', (_) => const _ColdStart()),
                      entry(
                        LucideIcons.circleDashed,
                        'Ring',
                        'Moves on, completed, rejected',
                        (_) => const RingMotionPage(),
                      ),
                      entry(
                        LucideIcons.fingerprintPattern,
                        'Payment',
                        'The button becomes the ring',
                        (_) => const PayPage(),
                      ),
                      entry(
                        LucideIcons.image,
                        'Page and picture',
                        'The picture flies to its page',
                        (_) => const FlightPage(),
                      ),
                      entry(LucideIcons.layoutGrid, 'Tabs', 'Fade-through and the pill', (_) => const _Tabs()),
                      entry(
                        LucideIcons.fingerprintPattern,
                        'Touch',
                        'Press, switches, digits, errors, sheets',
                        (_) => const TouchMotionPage(),
                      ),
                      entry(
                        LucideIcons.listOrdered,
                        'Lists and loading',
                        'Also notifications',
                        (_) => const ArrivalMotionPage(),
                      ),
                      entry(
                        LucideIcons.pencil,
                        'Drawn once',
                        'Icons, digits, bars, steps, a voice',
                        (_) => const DrawnMotionPage(),
                      ),
                      entry(
                        LucideIcons.refreshCw,
                        'Pull to refresh',
                        'The ball follows the pull',
                        (_) => const RefreshPage(),
                      ),
                    ],
                  ),
                  const SectionTitle('Parts'),
                  RowGroup(
                    children: [
                      entry(
                        LucideIcons.circleCheck,
                        'Buttons and fields',
                        'And everything one chooses with',
                        (_) => const ControlsPage(),
                      ),
                      entry(
                        LucideIcons.creditCard,
                        'Cards and rows',
                        'And their grey shapes',
                        (_) => const CardsPage(),
                      ),
                      entry(
                        LucideIcons.messageCircle,
                        'Bars and messages',
                        'Navigation, notices, empty places',
                        (_) => const MessagesPage(),
                      ),
                      entry(LucideIcons.eye, 'Ring, type and icons', 'In all sizes', (_) => const LookPage()),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The start of the app without its session: the mark, one round of the ring, then the Welcome page.
class _ColdStart extends StatefulWidget {
  const _ColdStart();

  @override
  State<_ColdStart> createState() => _ColdStartState();
}

class _ColdStartState extends State<_ColdStart> {
  bool _drawn = false;

  void _leave() => Navigator.pop(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WelcomePage.prepare(context);
  }

  @override
  Widget build(BuildContext context) => PageSwap(
    child: _drawn
        ? WelcomePage(onSignUp: _leave, onSignIn: _leave, onBrowse: _leave)
        : LaunchPage(onDrawn: () => setState(() => _drawn = true)),
  );
}

class _Tabs extends StatelessWidget {
  const _Tabs();

  @override
  Widget build(BuildContext context) => Shell(
    runningOrders: 2,
    pageOf: (tab) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TabHeader(tab.label, end: const BellButton(unread: 3, onTap: null)),
        const Padding(padding: EdgeInsets.all(AppPage.side), child: SampleServices()),
      ],
    ),
  );
}

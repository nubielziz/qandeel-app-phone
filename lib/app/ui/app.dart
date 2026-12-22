import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/launch/launch_page.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/navigation/app_stage.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/app/ui/navigation/shell.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/app/ui/theme/theme_choice.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/session/presentation/unreachable_page.dart';
import 'package:imei_hub/features/session/presentation/welcome_page.dart';
import 'package:material_ui/material_ui.dart';

final ThemeData _light = appTheme(Brightness.light);
final ThemeData _dark = appTheme(Brightness.dark);

/// The app: its themes, the notices over every page, and the area the session asks for.
class ImeiHubApp extends ConsumerWidget {
  const ImeiHubApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
    title: 'IMEI-HUB',
    debugShowCheckedModeBanner: false,
    theme: _light,
    darkTheme: _dark,
    themeMode: ref.watch(themeChoiceProvider),
    themeAnimationDuration: Motion.change,
    themeAnimationCurve: Motion.changeCurve,
    builder: (context, child) => NoticeHost(child: child!),
    home: const _StageView(),
  );
}

/// Shows the area of the app that fits the session. Pages that were opened over the old area leave with it.
class _StageView extends ConsumerStatefulWidget {
  const _StageView();

  @override
  ConsumerState<_StageView> createState() => _StageViewState();
}

class _StageViewState extends ConsumerState<_StageView> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ref.read(appStageProvider) is LaunchStage) WelcomePage.prepare(context);
  }

  @override
  Widget build(BuildContext context) {
    ref
      ..listen(appStageProvider, (before, now) {
        if (before.runtimeType != now.runtimeType) Navigator.of(context).popUntil((route) => route.isFirst);
      })
      ..listen(sessionControllerProvider, (_, session) {
        if (session case SignedOut(:final endedBy?)) NoticeHost.of(context).problem(failureText(endedBy));
      });
    final entrance = ref.read(entranceProvider.notifier);
    final stage = ref.watch(appStageProvider);
    // The areas share one route, so each says its own name to a screen reader. In the shop the open tab does that.
    final name = switch (stage) {
      LaunchStage() => 'IMEI-HUB',
      WelcomeStage() => 'Welcome',
      UnreachableStage() => UnreachablePage.title,
      ShopStage() => null,
    };
    return PageSwap(
      child: Semantics(
        key: ValueKey(stage.runtimeType),
        scopesRoute: true,
        namesRoute: name != null,
        explicitChildNodes: true,
        label: name,
        child: switch (stage) {
          LaunchStage() => LaunchPage(onDrawn: entrance.drawn),
          WelcomeStage() => WelcomePage(onBrowse: entrance.browse),
          UnreachableStage(:final failure) => UnreachablePage(failure: failure, onBrowse: entrance.browse),
          ShopStage() => Shell(pageOf: _pageOf),
        },
      ),
    );
  }

  static Widget _pageOf(AppTab tab) => Column(children: [TabHeader(tab.label)]);
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/device/app_lock.dart';
import 'package:imei_hub/app/ui/launch/launch_page.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/navigation/app_routes.dart';
import 'package:imei_hub/app/ui/navigation/app_stage.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/app/ui/navigation/running_orders.dart';
import 'package:imei_hub/app/ui/navigation/shell.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/app/ui/theme/theme_choice.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/account/presentation/own_password_gate.dart';
import 'package:imei_hub/features/catalog/presentation/home_page.dart';
import 'package:imei_hub/features/catalog/presentation/services_page.dart';
import 'package:imei_hub/features/notifications/presentation/notification_toasts.dart';
import 'package:imei_hub/features/orders/presentation/orders_page.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/session/presentation/unreachable_page.dart';
import 'package:imei_hub/features/session/presentation/welcome_page.dart';
import 'package:imei_hub/features/wallet/presentation/wallet_page.dart';
import 'package:material_ui/material_ui.dart';

final ThemeData _light = appTheme(Brightness.light);
final ThemeData _dark = appTheme(Brightness.dark);

/// The app: its themes, the notices over every page, and the area the session asks for.
class ImeiHubApp extends ConsumerWidget {
  const ImeiHubApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppLockBack(
    child: MaterialApp(
      title: 'IMEI-HUB',
      debugShowCheckedModeBanner: false,
      theme: _light,
      darkTheme: _dark,
      themeMode: ref.watch(themeChoiceProvider),
      themeAnimationDuration: Motion.change,
      themeAnimationCurve: Motion.changeCurve,
      navigatorObservers: [ref.watch(appRouterProvider)],
      builder: (context, child) => Go(
        routes: ref.watch(appRouterProvider),
        child: AppLockGate(
          child: NoticeHost(child: NotificationToasts(child: child!)),
        ),
      ),
      home: const _StageView(),
    ),
  );
}

/// Shows the area of the app that fits the session.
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
    ref.listen(sessionControllerProvider, (before, session) {
      if (session case SignedOut(:final endedBy?)) NoticeHost.of(context).problem(_whyEnded(before, endedBy));
    });
    final entrance = ref.read(entranceProvider.notifier);
    final stage = ref.watch(appStageProvider);
    // The areas share one route, so each says its own name to a screen reader. In the shop the open tab does that.
    final name = switch (stage) {
      LaunchStage() => 'IMEI-HUB',
      WelcomeStage() => 'Welcome',
      UnreachableStage(:final failure) => UnreachablePage.titleOf(failure),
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
          WelcomeStage() => WelcomePage(
            onBrowse: entrance.browse,
            onSignUp: () => Go.of(context).to(const AppDestination.signUp()),
            onSignIn: () => Go.of(context).to(const AppDestination.signIn()),
          ),
          UnreachableStage(:final failure) => UnreachablePage(failure: failure, onBrowse: entrance.browse),
          ShopStage() => Shell(
            key: ref.read(appRouterProvider).shell,
            pageOf: _pageOf,
            onOpen: ref.read(appRouterProvider).moved,
            runningOrders: ref.watch(runningOrdersProvider),
          ),
        },
      ),
    );
  }

  /// The API answers an old session and half a sign-in that took too long with the same code.
  static String _whyEnded(SessionState? before, Failure reason) => switch (reason.code) {
    ApiCodes.unauthorized when before is SignInPending => 'Your sign-in expired. Start again.',
    ApiCodes.unauthorized => 'You were signed out. Sign in again to continue.',
    _ => failureText(reason),
  };

  static Widget _pageOf(AppTab tab) => switch (tab) {
    AppTab.home => const HomePage(),
    AppTab.services => const ServicesPage(),
    AppTab.orders => const OwnPasswordGate.tab('Orders', child: OrdersPage()),
    AppTab.wallet => const OwnPasswordGate.tab('Wallet', child: WalletPage()),
  };
}

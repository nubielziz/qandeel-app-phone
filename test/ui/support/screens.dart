import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/gallery/motion_demos.dart';
import 'package:imei_hub/app/ui/gallery/part_demos.dart';
import 'package:imei_hub/app/ui/launch/launch_page.dart';
import 'package:imei_hub/app/ui/navigation/shell.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/features/session/presentation/unreachable_page.dart';
import 'package:imei_hub/features/session/presentation/welcome_page.dart';
import 'package:material_ui/material_ui.dart';

import 'pump.dart';

void _nothing() {}

/// Every screen of the app, as the tests of pictures and of accessibility show it.
final Map<String, WidgetBuilder> screens = {
  'launch': (_) => const LaunchPage(onDrawn: _nothing),
  'welcome': (_) => const WelcomePage(onSignUp: _nothing, onSignIn: _nothing, onBrowse: _nothing),
  'welcome_without_accounts': (_) => const WelcomePage(onBrowse: _nothing),
  'unreachable': (_) => const UnreachablePage(failure: NetworkFailure(), onBrowse: _nothing),
  'shell': (_) => Shell(pageOf: (tab) => Column(children: [TabHeader(tab.label)]), runningOrders: 2),
  'order_placed': (_) => const PlacedPage(),
};

/// The shared parts, each page as tall as it is.
const Map<String, (Widget, double)> parts = {
  'controls': (ControlsPage(), 2170),
  'cards': (CardsPage(), 2230),
  'messages': (MessagesPage(), 1420),
  'look': (LookPage(), 1660),
  'drawn': (DrawnMotionPage(), 960),
};

Widget _app(Widget home, Brightness brightness) => ProviderScope(
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: appTheme(brightness),
    builder: (context, child) => NoticeHost(child: child!),
    home: home,
  ),
);

/// Shows [home] and lets everything arrive that arrives once.
Future<void> showScreen(WidgetTester tester, Widget home, Brightness brightness) async {
  await tester.pumpWidget(_app(home, brightness));
  await loadPictures(tester);
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

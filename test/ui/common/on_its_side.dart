import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/form_boxes.dart';

import '../support/live.dart';

/// Phones that lie on their side, with the height of the keyboard there.
const onItsSide = [(Size(640, 360), 181.0), (Size(915, 412), 200.0)];

/// Shows [page] on such a phone, whose status bar is lower than on an upright one.
Future<void> showOnItsSide(LiveScreen screen, Widget page) async {
  screen.tester.view.padding = screen.tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
  await screen.show(page);
}

/// Opens the keyboard, or closes it with a [height] of 0.
Future<void> moveKeyboard(LiveScreen screen, double height) async {
  screen.tester.view.viewInsets = FakeViewPadding(bottom: height);
  await screen.settle();
}

/// Expects all of [part] where the form scrolls: under the title of the page, over the keyboard and over what stands on it.
void expectInSight(WidgetTester tester, Finder part) {
  final (rect, room) = (tester.getRect(part), tester.getRect(find.byType(BoxInView)));
  expect(room.bottom, lessThanOrEqualTo(tester.view.physicalSize.height - tester.view.viewInsets.bottom));
  expect(rect.top, greaterThanOrEqualTo(room.top));
  expect(rect.bottom, lessThanOrEqualTo(room.bottom));
}

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/pay_guard.dart';

import '../support/live.dart';

/// Taps [button] and then the same point of the screen again after each of [gaps], in milliseconds, whatever stands there by then.
/// The last tap has to land on the Pay button, which looks as if it could be used.
Future<void> tapInARow(LiveScreen screen, Finder button, List<int> gaps) async {
  final place = screen.tester.getCenter(button);
  await screen.tester.tapAt(place);
  await screen.tester.pump();
  for (final gap in gaps) {
    await screen.pass(gap);
    await screen.tester.tapAt(place);
    await screen.tester.pump();
  }
  await screen.pass(1000);
  final pay = find.descendant(of: find.byType(PayGuard), matching: find.byType(AppButton));
  expect(screen.tester.getRect(pay).contains(place), isTrue);
  expect(screen.tester.widget<AppButton>(pay).onTap, isNotNull);
}

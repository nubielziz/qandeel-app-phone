import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/times.dart';
import 'package:imei_hub/core/format/dates.dart';

import '../support/live.dart';

void main() {
  DateTime at(String moment) => DateTime.parse(moment);

  test('every time is in UTC, whatever the zone it came in', () {
    expect(clockTime(at('2026-11-09T01:30:00+03:00')), '22:30');
    expect(clockTimeUtc(at('2026-11-09T07:05:59Z').toLocal()), '07:05 UTC');
    expect(formatMonth(at('2025-03-01T01:00:00+03:00')), 'February 2025');
  });

  test('a day is named by its word, then by its date', () {
    String day(String moment) => dayWord(at(moment), now: testNow);
    expect(day('2026-11-09T00:00:00Z'), 'Today');
    expect(day('2026-11-08T23:59:59Z'), 'Yesterday');
    expect(day('2026-11-09T01:30:00+03:00'), 'Yesterday');
    expect(day('2026-11-07T23:59:59Z'), 'Nov 7, 2026');
    // The phone's clock is behind the shop's.
    expect(day('2026-11-10T00:01:00Z'), 'Today');
  });

  test('a list names a day once, and today not at its start', () {
    String? over(String moment, String? before) =>
        newDayWord(at(moment), before: before == null ? null : at(before), now: testNow);
    expect(over('2026-11-09T08:00:00Z', null), isNull);
    expect(over('2026-11-08T08:00:00Z', null), 'Yesterday');
    expect(over('2026-11-08T08:00:00Z', '2026-11-08T07:00:00Z'), isNull);
    // A conversation goes on to today, a list of news back from it.
    expect(over('2026-11-09T08:00:00Z', '2026-11-08T07:00:00Z'), 'Today');
    expect(over('2026-11-06T08:00:00Z', '2026-11-08T07:00:00Z'), 'Nov 6, 2026');
  });

  test('a row says day and time in short, and the year only when it is another one', () {
    String text(String moment) => dayAndTime(at(moment), now: testNow);
    expect(text('2026-11-09T08:30:00Z'), 'Today, 08:30');
    expect(text('2026-11-09T01:30:00+03:00'), 'Yesterday, 22:30');
    expect(text('2026-11-07T23:59:00Z'), '7 Nov, 23:59');
    expect(text('2025-12-20T11:48:00Z'), '20 Dec 2025, 11:48');
    expect(text('2026-11-10T00:01:00Z'), 'Today, 00:01');
  });
}

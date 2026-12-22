import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/format/dates.dart';

void main() {
  test('writes a date and a time in UTC with ordinary spaces', () {
    final moment = DateTime.utc(2026, 11, 9, 17, 45, 12);
    expect(formatDate(moment), 'Nov 9, 2026');
    expect(formatDateTime(moment), 'Nov 9, 2026, 5:45 PM UTC');
    expect(formatTime(moment), '5:45:12 PM UTC');
    expect(formatTime(DateTime.utc(2026, 11, 27, 0, 5, 9, 500)), '12:05:09 AM UTC');
    expect(formatTime(DateTime.utc(2026, 11, 27, 12)), '12:00:00 PM UTC');
    expect(formatShortTime(moment), '5:45 PM UTC');
    expect(formatMonth(moment), 'November 2026');
  });

  test('shows the UTC day whatever zone the value has', () {
    final local = DateTime.utc(2026, 11, 9, 23, 59).toLocal();
    expect(formatDateTime(local), 'Nov 9, 2026, 11:59 PM UTC');
    expect(formatDate(DateTime.parse('2026-11-10T01:00:00+03:00')), 'Nov 9, 2026');
    expect(formatMonth(DateTime.parse('2026-12-01T01:00:00+03:00')), 'November 2026');
  });

  test('says how long ago, then the date from a week on', () {
    final now = DateTime.utc(2026, 12, 7, 12);
    String ago(Duration time) => formatRelativeTime(now.subtract(time), now: now);
    expect(ago(const Duration(seconds: 59)), 'Just now');
    expect(ago(const Duration(seconds: -5)), 'Just now');
    expect(ago(const Duration(minutes: 1)), '1 minute ago');
    expect(ago(const Duration(minutes: 59, seconds: 59)), '59 minutes ago');
    expect(ago(const Duration(hours: 1)), '1 hour ago');
    expect(ago(const Duration(hours: 3, seconds: 59)), '3 hours ago');
    expect(ago(const Duration(days: 1)), '1 day ago');
    expect(ago(const Duration(days: 6, hours: 23)), '6 days ago');
    expect(ago(const Duration(days: 7)), 'Nov 30, 2026');
  });

  test('writes minutes as a delivery time', () {
    expect([0, 5, 60, 90, 120, 1440, 1441, 1500, 2880, 1440000].map(formatMinutes), [
      '0 min',
      '5 min',
      '1 hr',
      '1 hr 30 min',
      '2 hr',
      '1 day',
      '1 day 1 min',
      '1 day 1 hr',
      '2 days',
      '1,000 days',
    ]);
  });
}

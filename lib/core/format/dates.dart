import 'package:imei_hub/core/format/numbers.dart';
import 'package:intl/intl.dart';

// Every date is shown in UTC, the API's own zone. The patterns are spelled out so that the spaces are ordinary ones.
String _format(DateTime moment, String pattern) => DateFormat(pattern, 'en_US').format(moment.toUtc());

/// "Nov 9, 2026".
String formatDate(DateTime moment) => _format(moment, 'MMM d, y');

/// "Nov 9, 2026, 5:45 PM UTC": the zone is named, so a time is never ambiguous.
String formatDateTime(DateTime moment) => "${_format(moment, 'MMM d, y, h:mm a')} UTC";

/// "5:45:12 PM UTC", for a deadline minutes away.
String formatTime(DateTime moment) => "${_format(moment, 'h:mm:ss a')} UTC";

/// "5:45 PM UTC", for a moment of a day that is written elsewhere.
String formatShortTime(DateTime moment) => "${_format(moment, 'h:mm a')} UTC";

/// "November 2026".
String formatMonth(DateTime moment) => _format(moment, 'MMMM y');

/// How long ago something happened, then its date from a week on. A moment a little ahead of [now] is "Just now",
/// because clocks differ.
String formatRelativeTime(DateTime moment, {required DateTime now}) {
  final ago = now.difference(moment);
  if (ago.inMinutes < 1) return 'Just now';
  String count(int n, String unit) => '$n $unit${n == 1 ? '' : 's'} ago';
  if (ago.inHours < 1) return count(ago.inMinutes, 'minute');
  if (ago.inDays < 1) return count(ago.inHours, 'hour');
  if (ago.inDays < 7) return count(ago.inDays, 'day');
  return formatDate(moment);
}

/// A delivery time in minutes as "5 min", "1 hr 30 min" or "2 days".
String formatMinutes(int minutes) {
  final days = minutes ~/ 1440;
  final hours = minutes % 1440 ~/ 60;
  final rest = minutes % 60;
  final parts = [
    if (days > 0) '${formatNumber(days)} ${days == 1 ? 'day' : 'days'}',
    if (hours > 0) '$hours hr',
    if (rest > 0) '$rest min',
  ];
  return parts.isEmpty ? '0 min' : parts.join(' ');
}

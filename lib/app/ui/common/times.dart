import 'package:imei_hub/core/format/dates.dart';
import 'package:intl/intl.dart';

// The short times and days of the screens, beside the full ones of `core/format/dates.dart`. Like those they are in UTC.
String _format(DateTime moment, String pattern) => DateFormat(pattern, 'en_US').format(moment.toUtc());

/// "07:31", in a list that gives the day beside it.
String clockTime(DateTime moment) => _format(moment, 'HH:mm');

/// "07:31 UTC", where a person could take the time for that of the phone.
String clockTimeUtc(DateTime moment) => '${clockTime(moment)} UTC';

/// "March 2025", where the day says nothing.
String monthAndYear(DateTime moment) => _format(moment, 'MMMM y');

/// "Today", "Yesterday" or "Nov 6, 2026".
String dayWord(DateTime moment, {required DateTime now}) => _near(moment, now) ?? formatDate(moment);

/// The day over a row of a list, when it is not that of the row [before]; a list that begins today needs no word for it.
String? newDayWord(DateTime moment, {required DateTime? before, required DateTime now}) {
  final day = dayWord(moment, now: now);
  return day == dayWord(before ?? now, now: now) ? null : day;
}

/// "Today, 08:30", "Yesterday, 18:20" or "20 Dec, 11:48", with its year once that is another one: short enough for a row.
String dayAndTime(DateTime moment, {required DateTime now}) {
  final pattern = moment.toUtc().year == now.toUtc().year ? 'd MMM' : 'd MMM y';
  return '${_near(moment, now) ?? _format(moment, pattern)}, ${clockTime(moment)}';
}

/// The word of the last two days. A phone whose clock is a little behind still says "Today".
String? _near(DateTime moment, DateTime now) => switch (_dayOf(now).difference(_dayOf(moment)).inDays) {
  <= 0 => 'Today',
  1 => 'Yesterday',
  _ => null,
};

DateTime _dayOf(DateTime moment) {
  final utc = moment.toUtc();
  return DateTime.utc(utc.year, utc.month, utc.day);
}

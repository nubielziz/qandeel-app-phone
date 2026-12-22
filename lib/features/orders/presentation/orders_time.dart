import 'package:imei_hub/core/format/dates.dart';

/// When an order was placed or finished, short enough for a row: "Today, 08:30", "Yesterday, 18:20" or "20 Dec, 11:48", with its
/// year once that is another one. In UTC, as every date of the app; a phone whose clock is a little behind still says "Today".
String orderTime(DateTime moment, {required DateTime now}) {
  final at = moment.toUtc();
  final today = now.toUtc();
  final [month, day, year] = formatDate(at).replaceFirst(',', '').split(' ');
  final days = _dayOf(today).difference(_dayOf(at)).inDays;
  final date = switch (days) {
    <= 0 => 'Today',
    1 => 'Yesterday',
    _ => at.year == today.year ? '$day $month' : '$day $month $year',
  };
  return '$date, ${_two(at.hour)}:${_two(at.minute)}';
}

DateTime _dayOf(DateTime moment) => DateTime.utc(moment.year, moment.month, moment.day);

String _two(int number) => '$number'.padLeft(2, '0');

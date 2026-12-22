import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/remark.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/core/validation/field_issue.dart';
import 'package:imei_hub/features/wallet/application/statement_controllers.dart';
import 'package:imei_hub/features/wallet/domain/statement.dart';
import 'package:intl/intl.dart';

DateTime? _dayOf(String? text) => text == null ? null : DateTime.parse('${text}T00:00:00Z');

/// "Nov 1, 2026 to Nov 9, 2026".
String daysText(StatementRange range) => switch ((_dayOf(range.from), _dayOf(range.to))) {
  (null, null) => 'All days',
  (final from?, null) => 'From ${formatDate(from)}',
  (null, final to?) => 'Until ${formatDate(to)}',
  (final from?, final to?) => from == to ? formatDate(from) : '${formatDate(from)} to ${formatDate(to)}',
};

/// Asks for the days the statement shows. The days are those of UTC, as every date of the app.
Future<void> showDaysSheet(BuildContext context) =>
    showSheet<void>(context, label: 'Choose the days', builder: (_) => const _DaysSheet());

class _DaysSheet extends ConsumerStatefulWidget {
  const _DaysSheet();

  @override
  ConsumerState<_DaysSheet> createState() => _DaysSheetState();
}

class _DaysSheetState extends ConsumerState<_DaysSheet> {
  static const _quick = [7, 30, 90];

  late final DateTime _today;
  late final bool _narrowed;
  DateTime? _first;

  /// Null while only the first day is chosen, which then stands for itself.
  DateTime? _last;
  late DateTime _month;
  FieldIssue? _issue;

  @override
  void initState() {
    super.initState();
    final now = ref.read(clockProvider)().toUtc();
    _today = DateTime.utc(now.year, now.month, now.day);
    final range = ref.read(statementRangeProvider);
    _narrowed = range != const StatementRange.all();
    _first = _dayOf(range.from);
    _last = _dayOf(range.to);
    _show(_last ?? _today);
  }

  void _show(DateTime day) => _month = DateTime.utc(day.year, day.month);

  void _tap(DateTime day) => setState(() {
    _issue = null;
    final first = _first;
    if (first == null || _last != null || day.isBefore(first)) {
      _first = day;
      _last = null;
    } else {
      _last = day;
    }
  });

  void _chooseLast(int days) => setState(() {
    _issue = null;
    _first = _today.subtract(Duration(days: days - 1));
    _last = _today;
    _show(_today);
  });

  static String? _wire(DateTime? day) => day?.toIso8601String().substring(0, 10);

  void _apply(DateTime? first, DateTime? last) {
    final issue = ref.read(statementRangeProvider.notifier).choose(from: _wire(first), to: _wire(last));
    if (issue == null) {
      Navigator.pop(context);
    } else {
      setState(() => _issue = issue);
    }
  }

  @override
  Widget build(BuildContext context) {
    final first = _first;
    final last = _last ?? first;
    final length = first == null || last != _today ? null : _today.difference(first).inDays + 1;
    return SheetMessage(
      title: 'Choose the days',
      text: first == null
          ? 'Tap the first day and then the last one.'
          : daysText(StatementRange(from: _wire(first), to: _wire(last))),
      actions: [
        AppButton('Show', onTap: first == null ? null : () => _apply(first, last)),
        if (_narrowed) AppButton('Clear dates', kind: ButtonKind.outline, onTap: () => _apply(null, null)),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConnectedButtons<int?>(
            label: 'The last days',
            choices: [for (final days in _quick) Choice(days, '$days days')],
            value: length,
            onChanged: (days) => _chooseLast(days!),
          ),
          const SizedBox(height: 10),
          _Month(
            _month,
            today: _today,
            first: first,
            last: last,
            onDay: _tap,
            onMonth: (month) => setState(() => _month = month),
          ),
          Remark(error: _issue == null ? null : issueText(_issue!.code)),
        ],
      ),
    );
  }
}

/// One month, with the chosen days marked. A day that is still to come cannot be chosen.
class _Month extends StatelessWidget {
  const _Month(
    this.month, {
    required this.today,
    required this.first,
    required this.last,
    required this.onDay,
    required this.onMonth,
  });

  final DateTime month;
  final DateTime today;
  final DateTime? first;
  final DateTime? last;
  final ValueChanged<DateTime> onDay;
  final ValueChanged<DateTime> onMonth;

  /// Six weeks hold every month, so the sheet keeps its height.
  static const _weeks = 6;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final next = DateTime.utc(month.year, month.month + 1);
    // The week starts on Sunday, as in the rest of US English.
    final before = month.weekday % 7;
    return Column(
      children: [
        Row(
          children: [
            AppIconButton(
              LucideIcons.arrowLeft,
              label: 'Previous month',
              onTap: () => onMonth(DateTime.utc(month.year, month.month - 1)),
            ),
            Expanded(
              child: Semantics(
                header: true,
                liveRegion: true,
                child: Text(
                  DateFormat('MMMM y', 'en_US').format(month),
                  textAlign: TextAlign.center,
                  style: AppType.bodyStrong,
                ),
              ),
            ),
            AppIconButton(
              LucideIcons.arrowRight,
              label: 'Next month',
              color: next.isAfter(today) ? colors.lineStrong : null,
              onTap: next.isAfter(today) ? null : () => onMonth(next),
            ),
          ],
        ),
        ExcludeSemantics(
          child: Row(
            children: [
              for (final day in const ['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa'])
                Expanded(
                  child: Text(
                    day,
                    textAlign: TextAlign.center,
                    style: AppType.caption.copyWith(color: colors.inkFaint),
                  ),
                ),
            ],
          ),
        ),
        for (var week = 0; week < _weeks; week++)
          _week(context, DateTime.utc(month.year, month.month, week * 7 - before + 1)),
      ],
    );
  }

  Widget _week(BuildContext context, DateTime sunday) {
    final days = [for (var place = 0; place < 7; place++) DateTime.utc(sunday.year, sunday.month, sunday.day + place)];
    bool isChosen(DateTime day) =>
        day.month == month.month && first != null && !day.isBefore(first!) && !day.isAfter(last!);
    return CustomPaint(
      painter: _Band(days.indexWhere(isChosen), days.lastIndexWhere(isChosen), context.colors.accentSoft),
      child: Row(
        children: [
          for (final day in days)
            Expanded(
              child: day.month != month.month
                  ? const SizedBox(height: _Day.height)
                  : _Day(
                      day,
                      isEnd: day == first || day == last,
                      isChosen: isChosen(day),
                      isToday: day == today,
                      onTap: day.isAfter(today) ? null : () => onDay(day),
                    ),
            ),
        ],
      ),
    );
  }
}

/// Joins the chosen days of a week, from the circle of the first one to that of the last one.
class _Band extends CustomPainter {
  const _Band(this.from, this.to, this.color);

  /// The places in the week; -1 when none of its days is chosen.
  final int from;
  final int to;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (from == to) return;
    final day = size.width / 7;
    canvas.drawRRect(
      RRect.fromLTRBR(
        (from + 0.5) * day - _Day.mark / 2,
        (size.height - _Day.mark) / 2,
        (to + 0.5) * day + _Day.mark / 2,
        (size.height + _Day.mark) / 2,
        const Radius.circular(_Day.mark / 2),
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_Band old) => old.from != from || old.to != to || old.color != color;
}

class _Day extends StatelessWidget {
  const _Day(this.day, {required this.isEnd, required this.isChosen, required this.isToday, required this.onTap});

  static const height = 48.0;

  /// The circle around the first and the last day.
  static const mark = 40.0;

  final DateTime day;
  final bool isEnd;
  final bool isChosen;
  final bool isToday;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Pressable(
      onTap: onTap,
      label: formatDate(day),
      selected: isChosen,
      radius: BorderRadius.circular(14),
      child: SizedBox(
        height: height,
        child: Center(
          child: Container(
            width: mark,
            height: mark,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isEnd ? colors.primary : null,
              border: isToday && !isEnd ? Border.all(color: colors.accentInk) : null,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${day.day}',
                style: AppType.body.tabular.copyWith(
                  fontWeight: isEnd ? FontWeight.w700 : null,
                  color: isEnd
                      ? AppColors.onPrimary
                      : onTap == null
                      ? colors.control
                      : colors.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

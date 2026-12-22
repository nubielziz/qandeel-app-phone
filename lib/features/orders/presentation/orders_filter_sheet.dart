import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/files.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/features/orders/application/order_list_controllers.dart';
import 'package:imei_hub/features/orders/domain/order_filters.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/orders/presentation/orders_rows.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:material_ui/material_ui.dart';

/// The filters of a merchant's orders that have no place on the page, and the file of the orders they leave.
Future<void> showOrderFilters(BuildContext context) =>
    showSheet<void>(context, label: 'Filters', builder: (_) => const _OrderFilters());

extension OrderFiltersInSheet on MerchantOrderFilter {
  /// How many filters are set that only the sheet shows.
  int get inSheet => [
    status == OrderStatus.pending,
    type != null,
    from.isNotEmpty || to.isNotEmpty,
    sort != OrderSort.newest,
  ].where((set) => set).length;
}

class _OrderFilters extends ConsumerStatefulWidget {
  const _OrderFilters();

  @override
  ConsumerState<_OrderFilters> createState() => _OrderFiltersState();
}

class _OrderFiltersState extends ConsumerState<_OrderFilters> {
  /// No order is older than this.
  static final _firstDay = DateTime(2010);

  /// What the person set so far. The list follows with "Apply filters".
  late MerchantOrderFilter _draft = ref.read(merchantOrderFilterProvider);

  /// The search stands on the page and stays as it is there.
  void _apply() {
    final search = ref.read(merchantOrderFilterProvider).search;
    ref.read(merchantOrderFilterProvider.notifier).apply(_draft.copyWith(search: search));
  }

  Future<void> _choose<T>(
    String title,
    Map<T, String> choices,
    T chosen,
    MerchantOrderFilter Function(T value) change,
  ) async {
    // In a record, because null is a value here ("All") and also the answer of a closed sheet.
    final answer = await showChoiceSheet<({T value})>(
      context,
      title: title,
      choices: [for (final MapEntry(:key, :value) in choices.entries) (value: (value: key), label: value)],
      chosen: (value: chosen),
    );
    if (answer != null && mounted) setState(() => _draft = change(answer.value));
  }

  /// Lets the person take a day between [first] and [last]. The API counts its days in UTC, and so does the calendar.
  Future<void> _pickDay(String chosen, {required bool isFrom}) async {
    final now = ref.read(clockProvider)().toUtc();
    final today = DateTime(now.year, now.month, now.day);
    final last = DateTime.tryParse(isFrom ? _draft.to : '') ?? today;
    final first = DateTime.tryParse(isFrom ? '' : _draft.from) ?? _firstDay;
    final day = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(chosen) ?? last,
      currentDate: today,
      firstDate: first,
      lastDate: last,
      initialEntryMode: DatePickerEntryMode.calendarOnly,
      helpText: isFrom ? 'From' : 'To',
      builder: _inColours,
    );
    if (day == null || !mounted) return;
    final text = day.toIso8601String().substring(0, 10);
    setState(() => _draft = isFrom ? _draft.copyWith(from: text) : _draft.copyWith(to: text));
  }

  /// The calendar in the colours and the letters of the app.
  static Widget _inColours(BuildContext context, Widget? calendar) {
    final colors = context.colors;
    final button = TextButton.styleFrom(foregroundColor: colors.accentInk, textStyle: AppType.buttonSmall);
    return DatePickerTheme(
      data: DatePickerThemeData(
        backgroundColor: colors.over,
        dividerColor: colors.line,
        headerForegroundColor: colors.ink,
        headerHeadlineStyle: AppType.stageTitle,
        headerHelpStyle: AppType.smallStrong,
        subHeaderForegroundColor: colors.inkSoft,
        toggleButtonTextStyle: AppType.bodyStrong,
        weekdayStyle: AppType.smallStrong.copyWith(color: colors.inkFaint),
        dayStyle: AppType.body,
        yearStyle: AppType.body,
        cancelButtonStyle: button,
        confirmButtonStyle: button,
      ),
      // Its days have a fixed place, which larger digits do not fit into.
      child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: calendar!),
    );
  }

  Future<void> _export() async {
    // The file holds what the list shows, so both follow the same filters.
    _apply();
    final file = await ref.read(orderExportProvider.notifier).export();
    if (file == null || !mounted) return;
    unawaited(saveFile(context, ref, file));
    // A choice that was opened meanwhile lies on top, and it is not the one to close.
    if (ModalRoute.isCurrentOf(context) ?? false) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final export = ref.watch(orderExportProvider);
    final MerchantOrderFilter(:status, :type, :from, :to, :sort) = _draft;
    final statuses = {
      null: 'All',
      for (final status in OrderStatus.values)
        if (status != OrderStatus.unknown) status: orderStatusText(status),
    };
    final types = {
      null: 'All',
      for (final type in ServiceType.values)
        if (type != ServiceType.unknown) type: nameOfType(type),
    };
    const sorts = {
      OrderSort.newest: 'Newest first',
      OrderSort.oldest: 'Oldest first',
      OrderSort.totalDown: 'Highest total',
      OrderSort.totalUp: 'Lowest total',
    };
    final days = [
      ChoiceField(label: 'From', value: _dayText(from), hint: 'Any day', onTap: () => _pickDay(from, isFrom: true)),
      ChoiceField(label: 'To', value: _dayText(to), hint: 'Any day', onTap: () => _pickDay(to, isFrom: false)),
    ];
    return SheetMessage(
      title: 'Filters',
      actions: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Refusal.of(export.failure, padding: const EdgeInsets.only(bottom: 10)),
            AppButton(
              'Apply filters',
              onTap: () {
                _apply();
                Navigator.pop(context);
              },
            ),
          ],
        ),
        AppButton(
          'Export CSV',
          icon: LucideIcons.download,
          kind: ButtonKind.outline,
          busy: export.isRunning,
          onTap: _export,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          ChoiceField(
            label: 'Order status',
            value: statuses[status],
            onTap: () => _choose('Order status', statuses, status, (value) => _draft.copyWith(status: value)),
          ),
          ChoiceField(
            label: 'Type',
            value: types[type],
            onTap: () => _choose('Type', types, type, (value) => _draft.copyWith(type: value)),
          ),
          if (context.largeText)
            ...days
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [for (final day in days) Expanded(child: day)],
            ),
          ChoiceField(
            label: 'Sort by',
            value: sorts[sort],
            onTap: () => _choose('Sort by', sorts, sort, (value) => _draft.copyWith(sort: value)),
          ),
          if (_draft.inSheet > 0 || status != null)
            Align(
              alignment: Alignment.centerLeft,
              child: LinkButton(
                'Clear filters',
                icon: LucideIcons.x,
                onTap: () => setState(() => _draft = const MerchantOrderFilter()),
              ),
            ),
        ],
      ),
    );
  }

  static String? _dayText(String day) => day.isEmpty ? null : formatDate(DateTime.parse('${day}T00:00:00Z'));
}

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/days_sheet.dart';
import 'package:imei_hub/app/ui/common/files.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/features/orders/application/order_list_controllers.dart';
import 'package:imei_hub/features/orders/domain/order_filters.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/orders/presentation/orders_list.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:material_ui/material_ui.dart';

/// The filters of a merchant's orders that have no place on the page, and the file of the orders they leave.
Future<void> showOrderFilters(BuildContext context) =>
    showSheet<void>(context, label: 'Filters', builder: (_) => const _OrderFilters());

extension OrderFiltersInSheet on MerchantOrderFilter {
  /// How many filters are set that only the sheet shows.
  int get inSheet => [
    OrderGroup.of(statuses) == null,
    type != null,
    from.isNotEmpty || to.isNotEmpty,
    sort != OrderSort.newest,
  ].where((set) => set).length;
}

/// The statuses the sheet offers: the groups of the buttons on the page, and each of the two that are on their way alone.
enum _StatusChoice {
  all('All', {}),
  running('Pending and processing', OrderStatus.inProgress),
  pending('Pending', {OrderStatus.pending}),
  processing('Processing', {OrderStatus.processing}),
  completed('Completed', {OrderStatus.completed}),
  rejected('Rejected', {OrderStatus.rejected});

  const _StatusChoice(this.label, this.statuses);

  final String label;
  final Set<OrderStatus> statuses;

  static _StatusChoice of(Set<OrderStatus> statuses) => values.firstWhere(
    (choice) => choice.statuses.length == statuses.length && choice.statuses.containsAll(statuses),
    orElse: () => all,
  );
}

class _OrderFilters extends ConsumerStatefulWidget {
  const _OrderFilters();

  @override
  ConsumerState<_OrderFilters> createState() => _OrderFiltersState();
}

class _OrderFiltersState extends ConsumerState<_OrderFilters> {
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

  Future<void> _chooseDays() async {
    final days = await showDaysSheet(context, _days);
    if (days == null || !mounted) return;
    setState(() => _draft = _draft.copyWith(from: days.from ?? '', to: days.to ?? ''));
  }

  Days get _days => (from: _dayOf(_draft.from), to: _dayOf(_draft.to));

  static String? _dayOf(String day) => day.isEmpty ? null : day;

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
    final MerchantOrderFilter(:type, :sort) = _draft;
    final status = _StatusChoice.of(_draft.statuses);
    final statuses = {for (final choice in _StatusChoice.values) choice: choice.label};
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
            onTap: () =>
                _choose('Order status', statuses, status, (value) => _draft.copyWith(statuses: value.statuses)),
          ),
          ChoiceField(
            label: 'Type',
            value: types[type],
            onTap: () => _choose('Type', types, type, (value) => _draft.copyWith(type: value)),
          ),
          ChoiceField(label: 'Days', value: daysText(_days), onTap: _chooseDays),
          ChoiceField(
            label: 'Sort by',
            value: sorts[sort],
            onTap: () => _choose('Sort by', sorts, sort, (value) => _draft.copyWith(sort: value)),
          ),
          if (_draft.inSheet > 0 || status != _StatusChoice.all)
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
}

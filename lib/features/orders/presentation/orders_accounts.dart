import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/files.dart';
import 'package:imei_hub/app/ui/common/times.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/search_box.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/orders/application/order_list_controllers.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/orders/domain/order_filters.dart';
import 'package:imei_hub/features/orders/domain/retail_order.dart';
import 'package:imei_hub/features/orders/presentation/orders_filter_sheet.dart';
import 'package:imei_hub/features/orders/presentation/orders_list.dart';
import 'package:imei_hub/features/orders/presentation/orders_rows.dart';

/// The orders of a merchant, with a search, the states beside each other and a sheet for the other filters.
class MerchantOrders extends ConsumerStatefulWidget {
  const MerchantOrders({super.key});

  @override
  ConsumerState<MerchantOrders> createState() => _MerchantOrdersState();
}

class _MerchantOrdersState extends ConsumerState<MerchantOrders> {
  final _search = TextEditingController();
  Timer? _typing;

  void _apply(MerchantOrderFilter filter) => ref.read(merchantOrderFilterProvider.notifier).apply(filter);

  void _type(String text) {
    _typing?.cancel();
    final search = orderSearch(text);
    _typing = Timer(search.isEmpty ? Duration.zero : SearchBox.typingPause, () {
      final filter = ref.read(merchantOrderFilterProvider);
      if (filter.search != search) _apply(filter.copyWith(search: search));
    });
  }

  void _clear() {
    _typing?.cancel();
    _search.clear();
    _apply(const MerchantOrderFilter());
  }

  /// Runs on the page and not in the sheet: whoever closes the sheet meanwhile still gets the file, or the reason why there is none.
  Future<void> _export() => downloadAndSave(
    context,
    ref,
    download: ref.read(orderExportProvider.notifier).export,
    failure: () => ref.read(orderExportProvider).failure,
  );

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(merchantOrderFilterProvider);
    final orders = ref.watch(merchantOrdersProvider);
    final now = ref.watch(clockProvider)();
    // Keeps a running export while the sheet is closed.
    ref.listen(orderExportProvider, (_, _) {});
    return PagedOrders(
      orders,
      entries: [for (final order in orders.value?.items ?? const <MerchantOrder>[]) _entryOf(order, now)],
      wanted: filter,
      action: _FilterButton(filter.inSheet, onTap: () => showOrderFilters(context, onExport: _export)),
      tools: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SearchBox(
            controller: _search,
            // The longer words would be cut off in large text.
            hint: context.largeText ? 'Search orders' : 'Order number, IMEI or service',
            onChanged: _type,
          ),
          const SizedBox(height: 12),
          OrderStatusButtons(filter.statuses, onChanged: (statuses) => _apply(filter.copyWith(statuses: statuses))),
        ],
      ),
      // The order of the rows leaves none out.
      noMatch: filter.copyWith(sort: OrderSort.newest) == const MerchantOrderFilter()
          ? null
          : NoMatch(
              title: 'No orders match',
              text: 'Try other filters, or clear them to see all orders.',
              onClear: _clear,
            ),
      onRefresh: () => ref.read(merchantOrdersProvider.notifier).refresh(),
      onRetry: () => ref.invalidate(merchantOrdersProvider),
      onMore: () => ref.read(merchantOrdersProvider.notifier).loadMore(),
    );
  }

  OrderEntry _entryOf(MerchantOrder order, DateTime now) => OrderEntry(
    id: order.id,
    number: '#${order.id}',
    status: order.status,
    service: order.serviceName,
    type: order.serviceType,
    time: dayAndTime(order.createdAt, now: now),
    extra: switch (order.verificationStatus) {
      VerificationStatus.requested => 'Verification requested',
      VerificationStatus.accepted => 'Verification accepted',
      VerificationStatus.refunded => 'Refunded after verification',
      VerificationStatus.unknown || null => null,
    },
    price: moneyText(ref, order.totalPrice),
    onTap: () => Go.of(context).to(AppDestination.order('${order.id}')),
  );
}

/// Opens the sheet of the other filters and says how many of them are set.
class _FilterButton extends StatelessWidget {
  const _FilterButton(this.count, {required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      AppIconButton(LucideIcons.slidersHorizontal, label: count == 0 ? 'Filters' : 'Filters, $count set', onTap: onTap),
      if (count > 0)
        Positioned(
          top: 5,
          right: 4,
          child: ExcludeSemantics(
            child: IgnorePointer(
              child: CountBadge(count, ground: context.colors.primary, ink: AppColors.onPrimary),
            ),
          ),
        ),
    ],
  );
}

/// The orders of a customer, which can only be narrowed by their status.
class CustomerOrders extends ConsumerWidget {
  const CustomerOrders({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statuses = ref.watch(retailOrderStatusesProvider);
    final group = OrderGroup.of(statuses);
    final orders = ref.watch(retailOrdersProvider);
    final now = ref.watch(clockProvider)();
    final choose = ref.read(retailOrderStatusesProvider.notifier).choose;
    return PagedOrders(
      orders,
      entries: [for (final order in orders.value?.items ?? const <RetailOrder>[]) _entryOf(context, ref, order, now)],
      wanted: group,
      tools: OrderStatusButtons(statuses, onChanged: choose),
      noMatch: group == null || group == OrderGroup.all
          ? null
          : NoMatch(
              title: 'No ${group.label.toLowerCase()} orders',
              text: 'None of your orders has this status right now.',
              onClear: () => choose(const {}),
            ),
      onRefresh: () => ref.read(retailOrdersProvider.notifier).refresh(),
      onRetry: () => ref.invalidate(retailOrdersProvider),
      onMore: () => ref.read(retailOrdersProvider.notifier).loadMore(),
    );
  }

  static OrderEntry _entryOf(BuildContext context, WidgetRef ref, RetailOrder order, DateTime now) {
    final RetailOrder(:taxAmount, :paidIn, :trackingToken) = order;
    final price = moneyText(ref, order.totalPrice);
    final facts = [
      // The price of the API is without it.
      if (taxAmount.isPositive) 'Plus VAT ${moneyText(ref, taxAmount)}',
      if (paidIn != null) 'Paid in $paidIn',
    ];
    return OrderEntry(
      id: order.id,
      // Its page is opened with the token and knows no number.
      endKey: trackingToken?.hashCode,
      number: order.number,
      status: order.status,
      service: order.serviceName,
      time: dayAndTime(order.createdAt, now: now),
      paid: [price, ...facts].join(' · '),
      extra: facts.isEmpty ? null : facts.join(' · '),
      price: price,
      onTap: trackingToken == null ? null : () => Go.of(context).to(AppDestination.order(trackingToken)),
    );
  }
}

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/files.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/network/query.dart';
import 'package:imei_hub/features/orders/application/tracked_order_controllers.dart';
import 'package:imei_hub/features/orders/domain/order_result.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/orders/domain/tracked_order.dart';
import 'package:imei_hub/features/orders/presentation/order_file_button.dart';
import 'package:imei_hub/features/orders/presentation/order_frame.dart';
import 'package:imei_hub/features/orders/presentation/order_parts.dart';
import 'package:imei_hub/features/orders/presentation/order_result_card.dart';
import 'package:imei_hub/features/orders/presentation/order_states.dart';

/// The order that a tracking token opens, for a customer and for a visitor.
class TrackedOrderPage extends ConsumerWidget {
  const TrackedOrderPage(this.token, {super.key});

  static const _title = 'Your order';

  /// Opens the order without an account, so it is a password: it leaves the page only with "Copy the link".
  final String token;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final refresh = ref.watch(trackedOrderProvider(token).notifier).refresh;
    return Loaded(
      // An answer without an order is an answer too.
      ref.watch(trackedOrderProvider(token)).whenData((order) => (order: order)),
      waiting: const OrderWaiting(_title),
      onRetry: refresh,
      failure: (failure) => OrderNotShown(_title, failure: failure, onRetry: refresh),
      builder: (answer) => switch (answer.order) {
        final order? => _TrackedOrder(order, token: token),
        null => OrderNotShown(_title, failure: null, onRetry: refresh),
      },
    );
  }
}

class _TrackedOrder extends ConsumerWidget {
  const _TrackedOrder(this.order, {required this.token});

  final TrackedOrder order;
  final String token;

  /// A supplier writes the delivery time in its own words; only a plain span fits into the sentence.
  static final _span = RegExp(r'^\d.{0,22}$');

  bool _has(TimelineType type) => order.timeline.any((entry) => entry.type == type);

  static const _entryNames = {
    TimelineType.created: 'Order received',
    TimelineType.paid: 'Payment received',
    TimelineType.accepted: 'Accepted',
    TimelineType.completed: 'Completed',
    TimelineType.rejected: OrderMoment.rejected,
    TimelineType.refund: 'Refunded',
    TimelineType.reopened: 'Reopened',
  };

  List<OrderMoment> get _moments => [
    for (final entry in order.timeline)
      if (_entryNames[entry.type] case final name?) OrderMoment(name, entry.createdAt),
  ];

  List<Widget> get _inputs => [
    if (order.input case final input? when input.isNotEmpty) OrderValue('Device or input', input),
    if (order.quantity > 1) OrderValue('Quantity', formatNumber(order.quantity)),
  ];

  List<Widget> get _details => [
    ..._inputs,
    if (order.deliveryTime.isNotEmpty) OrderValue('Delivery time', order.deliveryTime),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final go = Go.of(context);
    final ended =
        order.completedAt ?? order.timeline.where((entry) => entry.type == TimelineType.rejected).lastOrNull?.createdAt;
    void support() => go.to(AppDestination.support(order: token));
    void services({String? search}) => go.to(AppDestination.services(search: search));
    final receipt = _ReceiptTile(token);
    return OrderFrame(
      title: TrackedOrderPage._title,
      action: AppIconButton(
        LucideIcons.link,
        label: 'Copy the link',
        color: AppColors.onStage,
        onTap: () => copyText(context, ref, _address(ref), done: 'Link copied', secret: true),
      ),
      headline: OrderHeadline(
        status: order.status,
        isPaid: _has(TimelineType.paid),
        service: order.serviceName,
        type: order.serviceType,
        waitingFor: _span.hasMatch(order.deliveryTime)
            ? 'Delivered within ${order.deliveryTime}'
            : 'The result will appear here',
        ended: endedText(order.status, placed: order.placedAt, ended: ended),
      ),
      onRefresh: () => refreshOrTell(context, ref.read(trackedOrderProvider(token).notifier).refresh),
      bottom: order.status == OrderStatus.rejected ? RejectedButtons(onServices: services, onSupport: support) : null,
      content: (context, {required isOver}) => !isOver
          ? [
              OrderSteps(_moments, status: order.status),
              OrderNote('This page shows the result as soon as it is ready.', onSupport: support),
              if (_details.isNotEmpty) OrderCard(title: 'Details', rows: _details),
              OrderTiles([receipt]),
            ]
          : order.status == OrderStatus.rejected
          ? [
              if (_has(TimelineType.refund))
                const ReturnedCard(title: 'Refunded', text: 'Your payment for this order was returned.'),
              OrderCard(
                title: 'Why',
                text: _has(TimelineType.refund)
                    ? 'This order could not be completed.'
                    : 'This order could not be completed. Check the progress below for a refund, or contact support.',
                rows: [..._inputs, ...momentRows(_moments)],
              ),
              OrderTiles([receipt]),
            ]
          : [
              OrderResultCard(
                order.result ?? const OrderResult(code: null, comment: null),
                commentTitle: 'Note from our team',
              ),
              OrderTiles([
                OrderTile(LucideIcons.refreshCw, 'Order again', onTap: () => services(search: order.serviceName)),
                receipt,
              ]),
              OrderNote('If something is wrong, our team can help.', onSupport: support),
              OrderCard(
                title: 'Details',
                rows: [
                  ..._details,
                  ...momentRows([
                    OrderMoment(_entryNames[TimelineType.created]!, order.placedAt),
                    if (order.completedAt case final at?) OrderMoment(_entryNames[TimelineType.completed]!, at),
                  ]),
                ],
              ),
            ],
    );
  }

  /// The page of the order on the website, which the app opens too.
  String _address(WidgetRef ref) => '${ref.read(environmentProvider).shopOrigin}/en/account/orders/${segment(token)}';
}

/// Downloads the tax receipt. The shop writes it a little after the payment.
class _ReceiptTile extends ConsumerWidget {
  const _ReceiptTile(this.token);

  final String token;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = receiptProvider(token);
    return OrderTile(
      LucideIcons.receipt,
      'Download receipt',
      busy: ref.watch(provider).isRunning,
      onTap: () => downloadAndSave(
        context,
        ref,
        download: ref.read(provider.notifier).download,
        failure: () => ref.read(provider).failure,
        missing: 'This order has no receipt.',
      ),
    );
  }
}

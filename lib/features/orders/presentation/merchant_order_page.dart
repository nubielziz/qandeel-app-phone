import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/common/quiet_toasts.dart';
import 'package:imei_hub/app/ui/device/phone_channel.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/imei_boxes.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/validation/imei.dart';
import 'package:imei_hub/features/notifications/domain/notification_item.dart';
import 'package:imei_hub/features/orders/application/merchant_order_controllers.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/orders/domain/order_action_notes.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/orders/presentation/order_action_sheet.dart';
import 'package:imei_hub/features/orders/presentation/order_file_button.dart';
import 'package:imei_hub/features/orders/presentation/order_frame.dart';
import 'package:imei_hub/features/orders/presentation/order_parts.dart';
import 'package:imei_hub/features/orders/presentation/order_result_card.dart';
import 'package:imei_hub/features/orders/presentation/order_states.dart';

/// One order of a merchant: its way while it runs, then its result or the amount that came back.
class MerchantOrderPage extends ConsumerWidget {
  const MerchantOrderPage(this.id, {super.key});

  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = 'Order #$id';
    final refresh = ref.watch(merchantOrderProvider(id).notifier).refresh;
    return QuietToasts(
      only: NotificationCategory.order,
      child: Loaded(
        ref.watch(merchantOrderProvider(id)),
        waiting: OrderWaiting(title),
        onRetry: refresh,
        failure: (failure) => OrderNotShown(title, failure: failure, onRetry: refresh),
        builder: (detail) => _MerchantOrder(detail, title: title),
      ),
    );
  }
}

class _MerchantOrder extends ConsumerWidget {
  const _MerchantOrder(this.detail, {required this.title});

  final MerchantOrderDetail detail;
  final String title;

  MerchantOrder get _order => detail.order;

  /// The main input when it is an IMEI. The API names every main input so, also a serial number or a user name.
  String? get _imei => switch (_order.imei) {
    final input? when isValidImei(input) => normalizeImei(input),
    _ => null,
  };

  String get _inputName => _imei == null ? 'Input' : 'IMEI';

  /// What the team or the supplier wrote as the result.
  List<String> get _written => [
    for (final text in [_order.result.code, _order.result.comment])
      if (text?.trim() case final words? when words.isNotEmpty) words,
  ];

  /// When the order was over; the API names the time of a completed one only.
  DateTime? get _endedAt =>
      _order.completedAt ?? detail.events.where((event) => event.type == OrderEventType.rejected).lastOrNull?.createdAt;

  /// Whether the amount went back to the wallet.
  bool get _isReturned =>
      _order.verificationStatus == VerificationStatus.refunded ||
      (_order.status == OrderStatus.rejected &&
          detail.events.any((event) => event.type == OrderEventType.release || event.type == OrderEventType.refund));

  /// Why the order was not completed, as the team or the supplier wrote it.
  String get _reason {
    final written = [
      _order.result.code,
      _order.result.comment,
      detail.events.where((event) => event.type == OrderEventType.rejected).lastOrNull?.message,
    ];
    // Without a reason the API writes no more than the state itself.
    const empty = {'', 'Rejected', 'Refunded'};
    return written.nonNulls.map((text) => text.trim()).where((text) => !empty.contains(text)).firstOrNull ??
        'This order could not be completed.';
  }

  /// The events that have words for a merchant. The others are the shop's own.
  List<OrderMoment> _moments(WidgetRef ref) => [
    for (final event in detail.events)
      if (_eventNames[event.type] case final name?)
        OrderMoment(
          name,
          event.createdAt,
          amount: event.type == OrderEventType.hold ? moneyText(ref, _order.totalPrice) : null,
          note: _explained.contains(event.type) && event.message.trim().isNotEmpty ? event.message.trim() : null,
        ),
  ];

  /// The events whose name does not say enough: with them stands what the shop wrote.
  static const _explained = {
    OrderEventType.release,
    OrderEventType.refund,
    OrderEventType.reopened,
    OrderEventType.verification,
  };

  static const _eventNames = {
    OrderEventType.created: 'Order received',
    OrderEventType.hold: 'Amount held',
    OrderEventType.accepted: 'Accepted',
    OrderEventType.completed: 'Completed',
    OrderEventType.rejected: OrderMoment.rejected,
    OrderEventType.release: 'Amount released',
    OrderEventType.refund: 'Refunded',
    OrderEventType.reopened: 'Reopened',
    OrderEventType.verification: 'Verification',
  };

  /// What was ordered. [withoutImei] where the IMEI stands in boxes of its own.
  List<Widget> _inputs({bool withoutImei = false}) => [
    if (_order.imei case final input? when !withoutImei && detail.answers.every((answer) => answer.value != input))
      ValueRow(_inputName, input),
    for (final OrderAnswer(:label, :value) in detail.answers)
      if (!withoutImei || value != _order.imei) ValueRow(label, value),
    if (_order.quantity > 1) ValueRow('Quantity', formatNumber(_order.quantity)),
  ];

  List<Widget> _price(WidgetRef ref) => [
    if (_order.quantity > 1) ValueRow('Unit price', moneyText(ref, _order.unitPrice)),
    ValueRow('Total', moneyText(ref, _order.totalPrice)),
  ];

  List<Widget> get _source => [if (_sourceNames[_order.source] case final source?) ValueRow('Placed from', source)];

  static const _sourceNames = {
    OrderSource.dhru: 'Dhru API',
    OrderSource.v1: 'REST API',
    OrderSource.portal: 'Portal',
    OrderSource.store: 'Online store',
    OrderSource.admin: 'Support team',
  };

  /// What a merchant hands on: the order and what it brought.
  String _summary(String state) => [
    title,
    _order.serviceName,
    if (_order.imei case final input?) '$_inputName: $input',
    state,
    if (_order.status == OrderStatus.completed)
      for (final words in _written) '\n$words',
    if (_order.status == OrderStatus.rejected) _reason,
  ].join('\n');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final order = _order;
    final go = Go.of(context);
    final ended = _endedAt;
    final headline = OrderHeadline(
      status: order.status,
      isPaid: detail.events.any((event) => event.type == OrderEventType.hold),
      service: order.serviceName,
      type: order.serviceType,
      waitingFor: 'The result will appear here',
      ended: endedText(order.status, placed: order.createdAt, ended: ended),
    );
    void support() => go.to(AppDestination.newTicket(order: order.id));
    return OrderFrame(
      orderKey: _order.id,
      title: title,
      action: AppIconButton(
        LucideIcons.share2,
        label: 'Share',
        color: AppColors.onStage,
        onTap: () => ref.read(phoneProvider).shareText(_summary(headline.state)),
      ),
      headline: headline,
      onRefresh: () => refreshOrTell(context, ref.read(merchantOrderProvider(order.id).notifier).refresh),
      bottom: order.status == OrderStatus.rejected
          ? RejectedButtons(onServices: () => go.to(const AppDestination.services()), onSupport: support)
          : null,
      running: _running(context, ref, support),
      over: order.status == OrderStatus.rejected ? _rejected(ref) : _completed(context, ref, support),
    );
  }

  List<Widget> _running(BuildContext context, WidgetRef ref, VoidCallback support) {
    final order = _order;
    final imei = _imei;
    return [
      OrderSteps(_moments(ref), status: order.status),
      // An order can hold words of the supplier before it is over, and keeps its result when the team opens it again.
      if (order.status.isOpen && (_written.isNotEmpty || order.result.fileId != null)) _result,
      if (imei != null)
        Surface(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ExcludeSemantics(child: Text('IMEI', style: AppType.smallStrong)),
              const SizedBox(height: 9),
              ImeiBoxes(imei),
            ],
          ),
        ),
      if (order.canCancel)
        AppButton(
          'Cancel order',
          kind: ButtonKind.outline,
          busy: _isActing(ref),
          onTap: () => askOrderAction(context, ref, order.id, OrderAction.cancel),
        ),
      OrderNote(orderActionNotes(order).cancel ?? 'If something is wrong, our team can help.', onSupport: support),
      OrderCard(
        title: 'Details',
        rows: [
          ..._inputs(withoutImei: imei != null),
          ..._price(ref),
          ..._source,
          ?_inputFile,
        ],
      ),
    ];
  }

  List<Widget> _completed(BuildContext context, WidgetRef ref, VoidCallback support) {
    final order = _order;
    return [
      if (_isReturned) _returned(ref),
      _result,
      OrderTiles([
        OrderTile(
          LucideIcons.refreshCw,
          'Order again',
          onTap: () => Go.of(context).orderAgain(
            order.serviceId,
            imei: _imei,
            quantity: order.quantity,
            inputs: {for (final OrderAnswer(:key, :value) in detail.answers) key: value},
          ),
        ),
        ?switch (order.verificationStatus) {
          VerificationStatus.requested => const OrderTile.done(LucideIcons.badgeCheck, 'Verification requested'),
          VerificationStatus.accepted => const OrderTile.done(LucideIcons.badgeCheck, 'Verification accepted'),
          VerificationStatus.refunded => const OrderTile.done(LucideIcons.badgeCheck, 'Refunded after verification'),
          _ when order.canVerify => OrderTile(
            LucideIcons.badgeCheck,
            'Request verification',
            busy: _isActing(ref),
            onTap: () => askOrderAction(context, ref, order.id, OrderAction.verify),
          ),
          _ => null,
        },
      ]),
      OrderNote(orderActionNotes(order).verify ?? 'If something is wrong, our team can help.', onSupport: support),
      OrderCard(
        title: 'Details',
        rows: [..._inputs(), ..._price(ref), ..._source, ...momentRows(_moments(ref)), ?_inputFile],
      ),
    ];
  }

  List<Widget> _rejected(WidgetRef ref) => [
    if (_isReturned) _returned(ref),
    OrderCard(
      title: 'Why',
      text: _reason,
      rows: [..._inputs(), if (!_isReturned) ..._price(ref), ...momentRows(_moments(ref)), ?_inputFile],
    ),
  ];

  /// Whether a request runs: its question can be closed before the answer.
  bool _isActing(WidgetRef ref) => ref.watch(orderActionProvider(_order.id)).isRunning;

  Widget get _result => OrderResultCard(
    _order.result,
    commentTitle: 'Comment',
    file: switch (_order.result.fileId) {
      final id? => OrderFileButton(id, 'Download the result file'),
      null => null,
    },
  );

  Widget _returned(WidgetRef ref) => ReturnedCard(
    title: moneyText(ref, _order.totalPrice, signed: true),
    text: 'Back in your wallet. You paid nothing.',
  );

  Widget? get _inputFile => switch (_order.inputFileId) {
    final id? => OrderFileButton(id, 'Download the input file'),
    null => null,
  };
}

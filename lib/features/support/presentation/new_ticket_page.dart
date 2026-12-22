import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/navigation/leaving.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/support/application/new_ticket_controllers.dart';
import 'package:imei_hub/features/support/domain/attachments.dart';
import 'package:imei_hub/features/support/domain/order_choices.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_forms.dart';
import 'package:imei_hub/features/support/presentation/new_ticket_files.dart';
import 'package:imei_hub/features/support/presentation/support_form.dart';

/// The form for a new ticket of the signed-in account. The new ticket opens in its place.
class NewTicketPage extends ConsumerStatefulWidget {
  const NewTicketPage({super.key, this.order, this.orderLink, this.topic});

  /// The id of the order the ticket is about.
  final int? order;

  /// The tracking token or the address of that order, where its id is not known.
  final String? orderLink;
  final TicketCategory? topic;

  @override
  ConsumerState<NewTicketPage> createState() => _NewTicketPageState();
}

class _NewTicketPageState extends ConsumerState<NewTicketPage> with LeavesOnce, TicketFormState {
  /// The order the person chose, with null for none of them. Null before a choice: the order of the page then counts.
  (int?,)? _chosen;

  /// What names the order the page was opened for: its id, or the token of a customer's. Empty for none.
  late final String _asked = widget.order?.toString() ?? orderTokenFrom(widget.orderLink ?? '');

  late final _ordersProvider = ticketOrdersProvider(_asked);

  @override
  TicketCategory? get startTopic => widget.topic;

  @override
  List<String> get names => const ['category', 'subject', 'message', 'orderId', 'fileIds'];

  @override
  ActionState<SentTicket> get sending => ref.read(newTicketProvider);

  /// The orders on offer. Before they are read, and when they cannot be, an order that was named by its id is there alone.
  TicketOrders get _orders {
    final read = ref.read(_ordersProvider).value;
    if (read != null) return read;
    final (id, family) = (merchantOrderId(_asked), ref.read(accountProvider)?.family);
    return ticketOrders(const [], asked: id == null || family == null ? null : OrderChoice.of(family, id));
  }

  int? get _order => switch (_chosen) {
    (final id,) => id,
    null => _orders.asked,
  };

  static String _labelOf(OrderChoice order) =>
      [order.number, ?order.service, if (order.date case final date?) formatDate(date)].join(' · ');

  Future<void> _chooseOrder(List<OrderChoice> offered) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final chosen = await showChoiceSheet<(int?,)>(
      context,
      title: 'Related order',
      choices: [
        (value: (null,), label: 'No related order'),
        for (final order in offered) (value: (order.id,), label: _labelOf(order)),
      ],
      chosen: (_order,),
    );
    if (chosen == null || !mounted) return;
    changed('orderId');
    setState(() => _chosen = chosen);
  }

  Future<void> _send() => send(
    () => ref
        .read(newTicketProvider.notifier)
        .send(
          AccountTicketForm(
            subject: subject.text,
            message: message.text,
            category: topic,
            orderId: _order,
            // The ticket does not leave without its order because the orders are not there yet.
            orderToken: _chosen == null && _order == null && !ref.read(_ordersProvider).hasValue ? _asked : '',
          ),
        ),
  );

  /// What was wrong with the files counts until their uploads ended. A ticket with a file needs no words.
  void _filesChanged(Attachments files) {
    if (files.isUploading) return;
    changed('fileIds');
    if (files.fileIds.isNotEmpty && message.text.trim().isEmpty) changed('message');
  }

  @override
  Widget build(BuildContext context) {
    ref
      ..watch(newTicketProvider)
      ..listen(newTicketProvider, answered)
      ..listen(newTicketFilesProvider, (_, files) => _filesChanged(files));
    final orders = ref.watch(_ordersProvider);
    return TicketFormFrame(
      intro: 'Tell us what happened. Our team answers in the conversation, and we email you if you miss a reply.',
      button: 'Open ticket',
      isSending: isSending,
      refusal: boxes.refusal,
      onSend: () => unawaited(_send()),
      children: [
        ...ticketFields,
        if (!orders.hasValue || _orders.offered.isNotEmpty) boxes.box('orderId', _orderField(orders)),
        boxes.box('fileIds', NewTicketFiles(error: boxes['fileIds'])),
      ],
    );
  }

  Widget _orderField(AsyncValue<TicketOrders> orders) {
    const label = 'Related order';
    const notLoaded = 'We could not load your orders.';
    final (:offered, :asked) = _orders;
    final id = _order;
    if (orders.hasError && offered.isEmpty) {
      return ChoiceField(
        label: label,
        optional: true,
        value: null,
        hint: 'Load your orders again',
        note: notLoaded,
        error: boxes['orderId'],
        attempt: boxes.attempt,
        onTap: () => refreshOrTell(context, ref.read(_ordersProvider.notifier).refresh),
      );
    }
    return ChoiceField(
      label: label,
      optional: true,
      value: switch (offered.where((order) => order.id == id).firstOrNull) {
        final order? => _labelOf(order),
        null => null,
      },
      hint: orders.isLoading ? 'Loading your orders' : 'No related order',
      note: switch (orders) {
        AsyncError() => notLoaded,
        AsyncData() when _asked.isNotEmpty && asked == null && _chosen == null =>
          'The order you came from is not among your orders.',
        _ => null,
      },
      error: boxes['orderId'],
      attempt: boxes.attempt,
      onTap: orders.isLoading && offered.isEmpty ? null : () => unawaited(_chooseOrder(offered)),
    );
  }
}

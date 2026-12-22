import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/navigation/leaving.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/support/application/new_ticket_controllers.dart';
import 'package:imei_hub/features/support/domain/attachments.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_forms.dart';
import 'package:imei_hub/features/support/presentation/new_ticket_files.dart';
import 'package:imei_hub/features/support/presentation/new_ticket_orders.dart';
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

  /// What names the order in [NewTicketPage.orderLink]: the token of a customer's, the id of a merchant's.
  late final String _link = orderTokenFrom(widget.orderLink ?? '');

  /// The id of the order the page was opened for, as far as it is known.
  late final int? _asked = switch (widget.order ?? int.tryParse(_link)) {
    final id? when id > 0 => id,
    _ => null,
  };

  @override
  TicketCategory? get startTopic => widget.topic;

  @override
  List<String> get boxes => const ['category', 'subject', 'message', 'orderId', 'fileIds'];

  @override
  ActionState<SentTicket> get sending => ref.read(newTicketProvider);

  /// The order of the page first when it is older than the ones on offer: only its number is known then.
  List<TicketOrder> _offered(List<TicketOrder> orders) {
    final (asked, family) = (_asked, ref.read(accountProvider)?.family);
    return [
      if (asked != null && family != null && orders.every((order) => order.id != asked))
        TicketOrder(asked, TicketOrder.numberOf(family, asked)),
      ...orders,
    ];
  }

  int? _orderOf(List<TicketOrder> offered) {
    if (_chosen case (final id,)) return id;
    return _asked ?? offered.where((order) => order.token == _link).firstOrNull?.id;
  }

  Future<void> _chooseOrder(List<TicketOrder> offered) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final chosen = await showChoiceSheet<(int?,)>(
      context,
      title: 'Related order',
      choices: [
        (value: (null,), label: 'No related order'),
        for (final order in offered) (value: (order.id,), label: order.label),
      ],
      chosen: (_orderOf(offered),),
    );
    if (chosen == null || !mounted) return;
    changed('orderId');
    setState(() => _chosen = chosen);
  }

  Future<void> _send() {
    final offered = _offered(ref.read(ticketOrdersProvider).value ?? const []);
    return send(
      () => ref
          .read(newTicketProvider.notifier)
          .send(
            AccountTicketForm(
              subject: subject.text,
              message: message.text,
              category: topic,
              orderId: _orderOf(offered),
              orderChoices: {for (final order in offered) order.id},
            ),
          ),
    );
  }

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
      ..listen(newTicketProvider, (_, state) => openSent(state))
      ..listen(newTicketFilesProvider, (_, files) => _filesChanged(files));
    final orders = ref.watch(ticketOrdersProvider);
    final offered = _offered(orders.value ?? const []);
    return TicketFormFrame(
      intro: 'Tell us what happened. Our team answers in the conversation, and we email you if you miss a reply.',
      button: 'Open ticket',
      isSending: isSending,
      refusal: refusal,
      onSend: () => unawaited(_send()),
      children: [
        ...ticketFields,
        if (orders.isLoading || orders.hasError || offered.isNotEmpty) box('orderId', _orderField(orders, offered)),
        box('fileIds', NewTicketFiles(error: problemOf('fileIds'))),
      ],
    );
  }

  Widget _orderField(AsyncValue<List<TicketOrder>> orders, List<TicketOrder> offered) {
    const label = 'Related order';
    const notLoaded = 'Your orders could not be loaded.';
    final id = _orderOf(offered);
    if (orders.hasError && offered.isEmpty) {
      return ChoiceField(
        label: label,
        optional: true,
        value: null,
        hint: 'Load your orders again',
        note: notLoaded,
        onTap: () => refreshOrTell(context, ref.read(ticketOrdersProvider.notifier).refresh),
      );
    }
    return ChoiceField(
      label: label,
      optional: true,
      value: offered.where((order) => order.id == id).firstOrNull?.label,
      hint: orders.isLoading ? 'Loading your orders' : 'No related order',
      note: orders.hasError ? notLoaded : null,
      error: problemOf('orderId'),
      attempt: attempt,
      onTap: orders.isLoading && offered.isEmpty ? null : () => unawaited(_chooseOrder(offered)),
    );
  }
}

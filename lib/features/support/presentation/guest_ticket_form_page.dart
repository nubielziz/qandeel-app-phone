import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/common/security_check.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/orders/application/tracked_order_controllers.dart';
import 'package:imei_hub/features/support/application/new_ticket_controllers.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_forms.dart';
import 'package:imei_hub/features/support/presentation/support_form.dart';
import 'package:imei_hub/features/support/presentation/support_sent.dart';

/// The form for a ticket without an account. The new ticket opens in its place, or its link comes by email.
class GuestTicketFormPage extends ConsumerStatefulWidget {
  const GuestTicketFormPage({super.key, this.order, this.topic});

  /// The tracking token or the address of the order the ticket is about. It is sent and never shown.
  final String? order;
  final TicketCategory? topic;

  @override
  ConsumerState<GuestTicketFormPage> createState() => _GuestTicketFormPageState();
}

/// What the order box says: no order, an order whose token the phone knows, or a link the person puts in.
sealed class _Order {
  const _Order();
}

final class _NoOrder extends _Order {
  const _NoOrder();
}

final class _KnownOrder extends _Order {
  const _KnownOrder(this.token);

  final String token;

  @override
  bool operator ==(Object other) => other is _KnownOrder && other.token == token;

  @override
  int get hashCode => token.hashCode;
}

final class _OtherOrder extends _Order {
  const _OtherOrder();
}

class _GuestTicketFormPageState extends ConsumerState<GuestTicketFormPage> with TicketFormState {
  final _email = TextEditingController();
  final _name = TextEditingController();
  final _link = TextEditingController();

  /// The order the page was opened for.
  late final String _given = orderTokenFrom(widget.order ?? '');
  late _Order _order = _given.isEmpty ? const _NoOrder() : _KnownOrder(_given);

  @override
  TicketCategory? get startTopic => widget.topic;

  @override
  List<String> get boxes => const ['email', 'name', 'category', 'subject', 'message', 'orderToken'];

  @override
  ActionState<SentTicket> get sending => ref.read(guestTicketProvider);

  @override
  void dispose() {
    _email.dispose();
    _name.dispose();
    _link.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final sent = await send(
      () => ref
          .read(guestTicketProvider.notifier)
          .send(
            GuestTicketForm(
              email: _email.text,
              name: _name.text,
              subject: subject.text,
              message: message.text,
              category: topic,
              order: switch (_order) {
                _KnownOrder(:final token) => token,
                _ => _link.text,
              },
            ),
          ),
    );
    if (sent?.page case final page? when mounted) Go.of(context).to(page, replace: true);
  }

  void _again() {
    subject.clear();
    message.clear();
    ref.read(guestTicketProvider.notifier).reset();
  }

  void _orderChanged() {
    changed('orderToken');
    changed('email');
  }

  Future<void> _chooseOrder(List<({_Order value, String label})> choices) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final chosen = await showChoiceSheet(context, title: 'Related order', choices: choices, chosen: _order);
    if (chosen == null || !mounted) return;
    _link.clear();
    setState(() {
      _order = chosen;
      _orderChanged();
    });
    if (chosen is _OtherOrder) {
      // The box is there only after the next frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) focusOf('orderToken').requestFocus();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sending = ref.watch(guestTicketProvider);
    final known = ref.watch(guestOrderListProvider).value ?? const [];
    if (sending case ActionDone(:final value) when value.page == null) return TicketSent(value, onAnother: _again);
    final choices = <({_Order value, String label})>[
      (value: const _NoOrder(), label: 'No related order'),
      if (_given.isNotEmpty && known.every((order) => order.token != _given))
        (value: _KnownOrder(_given), label: 'The order you came from'),
      for (final order in known)
        (value: _KnownOrder(order.token), label: '${order.label} · ${formatDate(order.savedAt)}'),
      (value: const _OtherOrder(), label: 'Another order'),
    ];
    final offersOrders = choices.length > 2;
    final namesOrder = _order is _KnownOrder || _link.text.trim().isNotEmpty;
    return TicketFormFrame(
      intro: 'Tell us what happened. Our team answers by email.',
      button: 'Send ticket',
      isSending: isSending,
      refusal: refusal,
      onSend: () => unawaited(_send()),
      children: [
        _emailField(optional: namesOrder),
        _nameField(),
        ...ticketFields,
        box(
          'orderToken',
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              if (offersOrders) _orderField(choices),
              // Also with a link that was typed before the phone's orders were read: what is sent is on screen.
              if (!offersOrders || _order is _OtherOrder || _link.text.isNotEmpty) _linkField(),
            ],
          ),
        ),
        const SecurityCheckCard(),
      ],
    );
  }

  Widget _emailField({required bool optional}) => box(
    'email',
    AppField(
      label: optional ? 'Email (optional)' : 'Email',
      controller: _email,
      focus: focusOf('email'),
      hint: 'name@example.com',
      note: optional
          ? 'Leave it empty to use the email of the order.'
          : 'We send our answers and a link to follow this ticket to this address.',
      error: problemOf('email'),
      attempt: attempt,
      keyboard: TextInputType.emailAddress,
      action: TextInputAction.next,
      autofill: const [AutofillHints.email],
      onChanged: (_) => changed('email'),
    ),
  );

  Widget _nameField() => box(
    'name',
    AppField(
      label: 'Your name (optional)',
      controller: _name,
      focus: focusOf('name'),
      error: problemOf('name'),
      attempt: attempt,
      keyboard: TextInputType.name,
      action: TextInputAction.next,
      capitals: TextCapitalization.words,
      autofill: const [AutofillHints.name],
      formatters: [LengthLimitingTextInputFormatter(ticketNameMax)],
      // The topic between them is not typed: the keyboard stays.
      onSubmitted: (_) => focusOf('subject').requestFocus(),
      onChanged: (_) => changed('name'),
    ),
  );

  /// The orders this phone knows, by the name of their service.
  Widget _orderField(List<({_Order value, String label})> choices) => ChoiceField(
    label: 'Related order (optional)',
    value: _order is _NoOrder ? null : choices.where((choice) => choice.value == _order).firstOrNull?.label,
    hint: 'No related order',
    error: _order is _OtherOrder ? null : problemOf('orderToken'),
    attempt: attempt,
    onTap: () => unawaited(_chooseOrder(choices)),
  );

  Widget _linkField() => AppField(
    label: 'Order link or tracking code (optional)',
    controller: _link,
    focus: focusOf('orderToken'),
    note: 'Paste the link of your order page or its tracking code. It attaches this ticket to your order.',
    error: problemOf('orderToken'),
    attempt: attempt,
    keyboard: TextInputType.url,
    action: TextInputAction.done,
    // Whether the email is optional depends on this box.
    onChanged: (_) => setState(_orderChanged),
  );
}

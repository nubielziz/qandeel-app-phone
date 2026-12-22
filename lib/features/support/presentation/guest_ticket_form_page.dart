import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/common/security_check.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/navigation/leaving.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/core/antibot/turnstile_check.dart';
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

/// What the order box says: the [token] of an order the phone knows, which is empty for none, or a link that is [typed].
typedef _Order = ({String token, bool typed});

const _Order _noOrder = (token: '', typed: false);
const _Order _otherOrder = (token: '', typed: true);

class _GuestTicketFormPageState extends ConsumerState<GuestTicketFormPage> with LeavesOnce, TicketFormState {
  final _email = TextEditingController();
  final _name = TextEditingController();
  final _link = TextEditingController();

  /// The order the page was opened for.
  late final String _given = orderTokenFrom(widget.order ?? '');
  late _Order _order = (token: _given, typed: false);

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

  Future<void> _send() => send(
    () => ref
        .read(guestTicketProvider.notifier)
        .send(
          GuestTicketForm(
            email: _email.text,
            name: _name.text,
            subject: subject.text,
            message: message.text,
            category: topic,
            order: _order.typed ? _link.text : _order.token,
          ),
        ),
  );

  void _again() {
    subject.clear();
    message.clear();
    ref.read(guestTicketProvider.notifier).reset();
  }

  /// Whether the email is needed depends on the order.
  void _setOrder(_Order order) {
    setState(() => _order = order);
    changed('orderToken');
    changed('email');
  }

  Future<void> _chooseOrder(List<({_Order value, String label})> choices) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final chosen = await showChoiceSheet(context, title: 'Related order', choices: choices, chosen: _order);
    if (chosen == null || !mounted) return;
    _link.clear();
    _setOrder(chosen);
    if (chosen.typed) {
      // The box is there only after the next frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) focusOf('orderToken').requestFocus();
      });
    }
  }

  /// The ticket waits until the person taps the check, which may be far under what is on screen.
  void _showCheck() {
    final check = ref.read(securityWidgetProvider).state.value;
    // Short, because it starts again with every step of the card that opens.
    if (sending.isRunning && check == TurnstileState.needsPerson) unawaited(leadTo('check', duration: Motion.touch));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(guestTicketProvider, (_, state) {
      openSent(state);
      _showCheck();
    });
    final sending = ref.watch(guestTicketProvider);
    final known = ref.watch(guestOrderListProvider).value ?? const [];
    if (sending case ActionDone(:final value) when value.page == null) return TicketSent(value, onAnother: _again);
    final choices = <({_Order value, String label})>[
      (value: _noOrder, label: 'No related order'),
      if (_given.isNotEmpty && known.every((order) => order.token != _given))
        (value: (token: _given, typed: false), label: 'The order you came from'),
      for (final order in known)
        (value: (token: order.token, typed: false), label: '${order.label} · ${formatDate(order.savedAt)}'),
      (value: _otherOrder, label: 'Another order'),
    ];
    final offersOrders = choices.length > 2;
    final namesOrder = _order.token.isNotEmpty || _link.text.trim().isNotEmpty;
    final form = TicketFormFrame(
      intro: 'Tell us what happened. Our team answers by email.',
      button: 'Send ticket',
      isSending: isSending,
      refusal: refusal,
      onSend: () => unawaited(_send()),
      check: box('check', const SecurityCheckCard()),
      children: [
        _emailField(optional: namesOrder),
        _nameField(),
        ...ticketFields,
        box(
          'orderToken',
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [if (offersOrders) _orderField(choices), if (!offersOrders || _order.typed) _linkField()],
          ),
        ),
      ],
    );
    return NotificationListener<ScrollMetricsNotification>(
      // The check opens, or the keyboard gives its room back.
      onNotification: (_) {
        _showCheck();
        return false;
      },
      child: form,
    );
  }

  Widget _emailField({required bool optional}) => box(
    'email',
    AppField(
      label: 'Email',
      optional: optional,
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
      label: 'Your name',
      optional: true,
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
    label: 'Related order',
    optional: true,
    value: _order == _noOrder ? null : choices.where((choice) => choice.value == _order).firstOrNull?.label,
    hint: 'No related order',
    error: _order.typed ? null : problemOf('orderToken'),
    attempt: attempt,
    onTap: () => unawaited(_chooseOrder(choices)),
  );

  Widget _linkField() => AppField(
    label: 'Order link or tracking code',
    optional: true,
    controller: _link,
    focus: focusOf('orderToken'),
    note: 'Paste the link of your order page or its tracking code. It attaches this ticket to your order.',
    error: problemOf('orderToken'),
    attempt: attempt,
    keyboard: TextInputType.url,
    action: TextInputAction.done,
    onChanged: (_) => _setOrder(_otherOrder),
  );
}

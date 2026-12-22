import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/form_boxes.dart';
import 'package:imei_hub/app/ui/common/form_frame.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/common/ticket_words.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/navigation/leaving.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_forms.dart';
import 'package:imei_hub/features/support/presentation/support_topics.dart';

/// What the two forms of a new ticket have in common: the topic, the subject and the message, and what the shop refused.
mixin TicketFormState<W extends ConsumerStatefulWidget> on LeavesOnce<W> {
  late TicketCategory topic = startTopic ?? TicketCategory.other;
  final subject = TextEditingController();
  final message = TextEditingController();

  /// The boxes of this form by the names of the API.
  late final boxes = FormBoxes(names, words: ticketFieldText);

  /// The topic that was picked before the form opened.
  TicketCategory? get startTopic;

  /// The names of its boxes in the order they are drawn.
  List<String> get names;

  /// How the ticket on its way stands.
  ActionState<SentTicket> get sending;

  /// Also after the answer: the page is then on its way to the new ticket.
  bool get isSending => sending.isRunning || sending is ActionDone<SentTicket>;

  /// The person changed a box.
  void changed(String name) => setState(() => boxes.changed(name));

  Future<void> send(Future<SentTicket?> Function() request) async {
    if (isSending) return;
    unawaited(request());
    await closeKeyboardOnceSent(() => mounted && sending.isRunning);
  }

  /// Says what was refused, or opens the new ticket in place of its form, also of one that was opened again while the ticket was
  /// on its way.
  void answered(ActionState<SentTicket>? _, ActionState<SentTicket> now) {
    setState(() => boxes.follow(now.failure));
    if (now case ActionDone(value: SentTicket(:final page?))) leave(() => Go.of(context).to(page, replace: true));
  }

  @override
  void dispose() {
    subject.dispose();
    message.dispose();
    boxes.dispose();
    super.dispose();
  }

  Future<void> _chooseTopic() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final chosen = await showChoiceSheet(
      context,
      title: 'Topic',
      choices: [
        for (final topic in TicketCategory.values)
          if (ticketTopicText(topic) case final words?) (value: topic, label: words),
      ],
      chosen: topic,
    );
    if (chosen == null || !mounted) return;
    changed('category');
    setState(() => topic = chosen);
  }

  /// The boxes for [topic], [subject] and [message].
  List<Widget> get ticketFields => [
    boxes.box(
      'category',
      ChoiceField(
        label: 'Topic',
        value: ticketTopicText(topic),
        leading: AppIcon(topic.icon, size: 19, color: context.colors.accentInk),
        error: boxes['category'],
        attempt: boxes.attempt,
        onTap: () => unawaited(_chooseTopic()),
      ),
    ),
    boxes.box(
      'subject',
      AppField(
        label: 'Subject',
        controller: subject,
        focus: boxes.focusOf('subject'),
        hint: 'A few words about the problem',
        error: boxes['subject'],
        attempt: boxes.attempt,
        action: TextInputAction.next,
        capitals: TextCapitalization.sentences,
        formatters: [LengthLimitingTextInputFormatter(ticketSubjectMax)],
        onChanged: (_) => changed('subject'),
      ),
    ),
    boxes.box(
      'message',
      AppField(
        label: 'How can we help?',
        controller: message,
        focus: boxes.focusOf('message'),
        hint: 'Describe what happened',
        // Longer text is refused and not cut: what was pasted would lose its end.
        note: 'Add the order number and the steps you took. Up to ${formatNumber(ticketMessageMax)} characters.',
        error: boxes['message'],
        attempt: boxes.attempt,
        lines: 6,
        keyboard: TextInputType.multiline,
        action: TextInputAction.newline,
        capitals: TextCapitalization.sentences,
        onChanged: (_) => changed('message'),
      ),
    ),
  ];
}

/// The page around the boxes of a new ticket, with the button that sends them.
class TicketFormFrame extends StatelessWidget {
  const TicketFormFrame({
    required this.intro,
    required this.button,
    required this.isSending,
    required this.refusal,
    required this.onSend,
    required this.children,
    super.key,
    this.check,
    this.unsure,
  });

  final String intro;
  final String button;
  final bool isSending;
  final Failure? refusal;
  final VoidCallback onSend;

  /// The boxes. They take no tap while the ticket is on its way: what is sent no longer changes.
  final List<Widget> children;

  /// The anti-bot check under them. It can ask for a tap while the ticket waits for it.
  final Widget? check;

  /// What the person can look at when nobody knows whether the ticket arrived.
  final String? unsure;

  @override
  Widget build(BuildContext context) => AppPage(
    bar: const TopBar('New ticket'),
    child: FormFrame(
      refusal: Refusal.of(
        refusal,
        action: switch (unsure) {
          final unsure? when refusal?.isOutcomeUnknown ?? false => Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(unsure, style: AppType.small.copyWith(color: context.colors.inkSoft)),
          ),
          _ => null,
        },
      ),
      button: AppButton(button, onTap: onSend, busy: isSending),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Text(intro, style: AppType.body.copyWith(color: context.colors.inkSoft)),
          IgnorePointer(
            ignoring: isSending,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: children),
          ),
          ?check,
        ],
      ),
    ),
  );
}

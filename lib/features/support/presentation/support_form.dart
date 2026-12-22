import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/common/ticket_words.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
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
  final _keys = <String, GlobalKey>{};
  final _focuses = <String, FocusNode>{};

  /// Counts the tries to send.
  int attempt = 0;

  /// The boxes that were changed since the last try: what was wrong with them may no longer be.
  final _changed = <String>{};

  /// The topic that was picked before the form opened.
  TicketCategory? get startTopic;

  /// The fields that have a box in this form, by the names of the API, in the order they are drawn.
  List<String> get boxes;

  /// How the ticket on its way stands.
  ActionState<SentTicket> get sending;

  /// Also after the answer: the page is then on its way to the new ticket.
  bool get isSending => sending.isRunning || sending is ActionDone<SentTicket>;

  /// What is wrong with the box of this field.
  String? problemOf(String field) => switch (_fieldsOf(sending.failure).where((wrong) => wrong.field == field)) {
    final wrong when wrong.isNotEmpty && !_changed.contains(field) => ticketFieldText(wrong.first),
    _ => null,
  };

  /// Why the form as a whole was refused; null when its boxes say it.
  Failure? get refusal {
    final failure = sending.failure;
    final fields = _fieldsOf(failure);
    return fields.isNotEmpty && fields.every((wrong) => boxes.contains(wrong.field)) ? null : failure;
  }

  static List<FieldFailure> _fieldsOf(Failure? failure) => switch (failure) {
    ValidationFailure(:final fields) || ApiFailure(:final fields) => fields,
    _ => const [],
  };

  FocusNode focusOf(String field) => _focuses[field] ??= FocusNode();

  /// Puts a box where [send] finds it.
  Widget box(String field, Widget child) => KeyedSubtree(key: _keys[field] ??= GlobalKey(), child: child);

  /// The person changed a box.
  void changed(String field) {
    if (problemOf(field) != null) setState(() => _changed.add(field));
  }

  /// Runs [request] and leads to the first box that is wrong when it was refused.
  Future<void> send(Future<SentTicket?> Function() request) async {
    if (isSending) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      attempt++;
      _changed.clear();
    });
    await request();
    if (!mounted) return;
    final wrong = boxes.where((field) => problemOf(field) != null).firstOrNull;
    if (wrong != null) await leadTo(wrong);
  }

  /// Opens the new ticket in place of its form, also of one that was opened again while the ticket was on its way.
  void openSent(ActionState<SentTicket> state) {
    if (state case ActionDone(value: SentTicket(:final page?))) leave(() => Go.of(context).to(page, replace: true));
  }

  /// Scrolls to a [box] and gives it the focus when it can be typed into.
  Future<void> leadTo(String field, {Duration duration = Motion.change}) async {
    // A box that is not shown now has no place for its focus.
    if (_focuses[field] case final focus? when focus.context != null) focus.requestFocus();
    // The focus first scrolls just far enough for the caret; the sentence under the box is to be seen too.
    await WidgetsBinding.instance.endOfFrame;
    final box = _keys[field]?.currentContext;
    if (box == null || !box.mounted) return;
    await Scrollable.ensureVisible(box, alignment: 0.05, duration: box.motion(duration), curve: Motion.enterCurve);
  }

  @override
  void dispose() {
    subject.dispose();
    message.dispose();
    for (final focus in _focuses.values) {
      focus.dispose();
    }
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
    box(
      'category',
      ChoiceField(
        label: 'Topic',
        value: ticketTopicText(topic),
        leading: AppIcon(topic.icon, size: 19, color: context.colors.accentInk),
        error: problemOf('category'),
        attempt: attempt,
        onTap: () => unawaited(_chooseTopic()),
      ),
    ),
    box(
      'subject',
      AppField(
        label: 'Subject',
        controller: subject,
        focus: focusOf('subject'),
        hint: 'A few words about the problem',
        error: problemOf('subject'),
        attempt: attempt,
        action: TextInputAction.next,
        capitals: TextCapitalization.sentences,
        formatters: [LengthLimitingTextInputFormatter(ticketSubjectMax)],
        onChanged: (_) => changed('subject'),
      ),
    ),
    box(
      'message',
      AppField(
        label: 'How can we help?',
        controller: message,
        focus: focusOf('message'),
        hint: 'Describe what happened',
        // Longer text is refused and not cut: what was pasted would lose its end.
        note: 'Add the order number and the steps you took. Up to ${formatNumber(ticketMessageMax)} characters.',
        error: problemOf('message'),
        attempt: attempt,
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

  @override
  Widget build(BuildContext context) => AppPage(
    bar: const TopBar('New ticket'),
    bottom: BottomBar(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // On a small phone the keyboard leaves no room for both: while it is open, the boxes go first.
          Offstage(
            offstage: MediaQuery.viewInsetsOf(context).bottom > 0,
            child: Refusal.of(refusal, padding: const EdgeInsets.only(bottom: 12)),
          ),
          AppButton(button, onTap: onSend, busy: isSending),
        ],
      ),
    ),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(AppPage.side, 6, AppPage.side, 24),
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

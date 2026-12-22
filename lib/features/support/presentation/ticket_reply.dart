import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/files.dart';
import 'package:imei_hub/app/ui/common/ticket_words.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/between.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/features/files/domain/file_size.dart';
import 'package:imei_hub/features/support/application/conversation_controller.dart';
import 'package:imei_hub/features/support/domain/attachments.dart';
import 'package:imei_hub/features/support/domain/reply_box.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';
import 'package:imei_hub/features/support/domain/ticket_chat.dart';
import 'package:imei_hub/features/support/presentation/ticket_bar.dart';
import 'package:intl/intl.dart' show Bidi;
import 'package:material_ui/material_ui.dart';

/// The lower edge of a conversation: the box for a reply, or once the ticket is closed what that means and the way to a new one.
class TicketReplyBar extends ConsumerWidget {
  const TicketReplyBar(this.access, {super.key});

  final TicketAccess access;

  /// What the messages and this bar share: the height of the phone without its bars, the keyboard and the bar at the top.
  static double _roomOf(BuildContext context) {
    final view = MediaQuery.of(context);
    // The frame of a page keeps the upper bar of the phone from what stands at its lower edge.
    final above = MediaQueryData.fromView(View.of(context)).viewPadding.top + TicketBar.height;
    return view.size.height - above - math.max(view.viewInsets.bottom, view.viewPadding.bottom);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final state = ref.watch(conversationProvider(access));
    if (state is! ConversationReady) return const SizedBox.shrink();
    final chat = state.chat;
    final view = MediaQuery.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.over,
        border: Border(top: BorderSide(color: colors.navigationLine)),
      ),
      child: Padding(
        // The larger of both: a keyboard on its way up is lower than the system bar at first.
        padding: EdgeInsets.only(bottom: math.max(view.viewInsets.bottom, view.viewPadding.bottom)),
        child: DefaultTextStyle.merge(
          style: AppType.body.copyWith(color: colors.ink),
          child: chat.reply.closed
              ? _ClosedNotice(chat.reply, newTicket: () => Go.of(context).to(chat.newTicket))
              : _ReplyBox(chat, ref.read(conversationProvider(access).notifier)),
        ),
      ),
    );
  }
}

/// The text being written, its files and the button that sends them. What was written stays when it could not be sent.
class _ReplyBox extends ConsumerStatefulWidget {
  const _ReplyBox(this.chat, this.controller);

  final TicketChat chat;
  final ConversationController controller;

  @override
  ConsumerState<_ReplyBox> createState() => _ReplyBoxState();
}

class _ReplyBoxState extends ConsumerState<_ReplyBox> {
  static const _lines = 5;
  static const _fieldMargin = EdgeInsets.symmetric(horizontal: 16, vertical: 13);

  late final TextEditingController _text = TextEditingController(text: widget.chat.reply.draft);

  @override
  void didUpdateWidget(_ReplyBox old) {
    super.didUpdateWidget(old);
    // Every letter goes to the controller at once, so another text here is its own: empty after a message was sent.
    final draft = widget.chat.reply.draft;
    if (draft != _text.text) {
      _text.value = TextEditingValue(
        text: draft,
        selection: TextSelection.collapsed(offset: draft.length),
      );
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Why the last message was not sent, by its first wrong part when the failure names one; null when nothing is in its way.
  static String? _sendingProblem(TicketChat chat) => switch (chat.sendFailure) {
    null => null,
    ValidationFailure(:final fields) || ApiFailure(:final fields) when fields.isNotEmpty => switch (fields.first) {
      // Said only as long as it is true: the files finish by themselves.
      FieldFailure(code: 'uploads_running') when !chat.attachments.isUploading => null,
      final field => ticketFieldText(field),
    },
    final failure => failureText(failure),
  };

  Future<void> _attach() async {
    final files = await chooseFiles(context, ref, several: true);
    if (mounted && files.isNotEmpty) widget.controller.pick(files);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final TicketChat(:reply, :attachments, :sending, :sendFailure, :conversation) = widget.chat;
    final problem = _sendingProblem(widget.chat);
    final hasContent = reply.draft.trim().isNotEmpty || attachments.activeCount > 0;
    final full = attachments.activeCount >= maxAttachments;
    final room = TicketReplyBar._roomOf(context);
    final input = AppType.input.copyWith(color: colors.ink, fontWeight: FontWeight.w400);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: math.max(room * 0.3, 0)),
          child: SingleChildScrollView(
            reverse: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (conversation.status == TicketStatus.pending)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: Text(
                      'We are waiting for your reply.',
                      style: AppType.small.copyWith(color: colors.inkFaint),
                    ),
                  ),
                Opening(
                  child: attachments.chips.isEmpty
                      ? null
                      : _ChosenFiles(attachments, onRemove: widget.controller.removeFile),
                ),
                Refusal(
                  problem,
                  reference: problem == null ? null : failureReference(sendFailure!),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 14, 8, 13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AppIconButton(
                LucideIcons.paperclip,
                label: 'Attach a file',
                color: full ? colors.disabledInk : colors.inkSoft,
                onTap: full ? null : _attach,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Material(
                  color: colors.reply,
                  borderRadius: BorderRadius.circular(24),
                  child: Semantics(
                    label: 'Your reply',
                    child: TextField(
                      controller: _text,
                      onChanged: widget.controller.write,
                      minLines: 1,
                      // Flutter takes the line breaks out of the text of a field that has only one.
                      maxLines: (room * 0.3 ~/ context.lineOf(input)).clamp(2, _lines),
                      keyboardType: TextInputType.multiline,
                      textInputAction: TextInputAction.newline,
                      textCapitalization: TextCapitalization.sentences,
                      textDirection: Bidi.startsWithRtl(reply.draft) ? TextDirection.rtl : TextDirection.ltr,
                      style: input,
                      cursorWidth: 2,
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        contentPadding: _fieldMargin,
                        hintText: context.largeText ? 'Your reply…' : 'Write your reply…',
                        hintMaxLines: 1,
                        hintStyle: input.copyWith(color: colors.inkFaint),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _SendButton(busy: sending, onTap: hasContent ? () => unawaited(widget.controller.send()) : null),
            ],
          ),
        ),
      ],
    );
  }
}

/// The round button at the end of the reply box. Grey while there is nothing to send.
class _SendButton extends StatelessWidget {
  const _SendButton({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Pressable(
      onTap: onTap,
      busy: busy,
      label: busy ? 'Sending your reply' : 'Send reply',
      radius: BorderRadius.circular(24),
      child: Between(
        on: onTap != null,
        builder: (context, ready, child) => Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: Color.lerp(colors.sendIdle, colors.primary, ready), shape: BoxShape.circle),
          child: child,
        ),
        child: LoadingSwap(
          ready: !busy,
          waiting: const OrbitSpinner(size: 28, color: AppColors.onPrimary),
          child: const SizedBox.square(
            dimension: 28,
            child: Center(child: AppIcon(LucideIcons.send, size: 20, color: AppColors.onPrimary)),
          ),
        ),
      ),
    );
  }
}

/// The files of the message being written, how far each is and what is wrong with it.
class _ChosenFiles extends StatelessWidget {
  const _ChosenFiles(this.attachments, {required this.onRemove});

  final Attachments attachments;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        for (final chip in attachments.chips)
          _ChosenFile(chip, key: ValueKey(chip.key), onRemove: () => onRemove(chip.key)),
        if (attachments.note case final note?)
          Semantics(
            liveRegion: true,
            child: Text(issueText(note.code), style: AppType.small.copyWith(color: context.colors.danger)),
          ),
      ],
    ),
  );
}

class _ChosenFile extends StatelessWidget {
  const _ChosenFile(this.chip, {required this.onRemove, super.key});

  final AttachmentChip chip;
  final VoidCallback onRemove;

  static String _uploading(int sent, int total) {
    // What was sent counts the frame of the request too.
    final percent = total <= 0 ? 0 : math.min(100, sent * 100 ~/ total);
    return percent == 0 ? 'Uploading…' : 'Uploading… $percent%';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (words, wrong) = switch (chip.status) {
      AttachmentUploading(:final sent, :final total) => (_uploading(sent, total), false),
      AttachmentDone() => (formatFileSize(chip.size), false),
      AttachmentRefused(:final issue) => (issueText(issue.code), true),
      AttachmentFailed(:final failure) => (failureText(failure), true),
    };
    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.fromLTRB(12, 2, 2, 2),
      decoration: BoxDecoration(
        color: wrong ? colors.dangerSoft : colors.sunken,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 22,
            child: chip.status is AttachmentUploading
                ? OrbitSpinner(size: 22, color: colors.accentInk)
                : AppIcon(
                    wrong ? LucideIcons.circleAlert : LucideIcons.fileText,
                    size: 20,
                    color: wrong ? colors.danger : colors.inkSoft,
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Semantics(
              container: true,
              liveRegion: wrong,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(chip.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.smallStrong),
                    Text(words, style: AppType.caption.copyWith(color: wrong ? colors.danger : colors.inkFaint)),
                  ],
                ),
              ),
            ),
          ),
          AppIconButton(LucideIcons.x, label: 'Remove ${chip.name}', size: 18, color: colors.inkSoft, onTap: onRemove),
        ],
      ),
    );
  }
}

/// Says that the ticket takes no more replies, what became of the one being written, and where to go on.
class _ClosedNotice extends StatelessWidget {
  const _ClosedNotice(this.reply, {required this.newTicket});

  final ReplyBox reply;
  final VoidCallback newTicket;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final soft = AppType.small.copyWith(color: colors.inkSoft);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: TicketReplyBar._roomOf(context) * 0.65),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: RiseIn(
          rises: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const IconTile(LucideIcons.lock),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Semantics(
                      container: true,
                      liveRegion: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          const Text('This ticket is closed', style: AppType.bodyStrong),
                          Text(
                            'Our team closed it as resolved, so it takes no more replies. If you still need help, open a new '
                            'ticket.',
                            style: soft,
                          ),
                          if (reply.discarded)
                            Text('The reply you were writing was not sent and has been cleared.', style: soft),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (reply.unsentText case final unsent?) ...[const SizedBox(height: 14), _Unsent(unsent)],
              const SizedBox(height: 14),
              AppButton('Open a new ticket', kind: ButtonKind.outline, onTap: newTicket),
            ],
          ),
        ),
      ),
    );
  }
}

/// The text that arrived too late, to be copied.
class _Unsent extends ConsumerWidget {
  const _Unsent(this.text);

  final String text;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 4, 6, 14),
      decoration: BoxDecoration(color: colors.sunken, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(child: Text('Your message (not sent)', style: AppType.smallStrong)),
              LinkButton(
                'Copy',
                icon: LucideIcons.copy,
                onTap: () => unawaited(copyText(context, ref, text, done: 'Message copied')),
              ),
              const SizedBox(width: 8),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              text,
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
              textDirection: Bidi.startsWithRtl(text) ? TextDirection.rtl : TextDirection.ltr,
              style: AppType.body,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'The ticket was closed before your message arrived. Copy it if you still need it.',
            style: AppType.caption.copyWith(color: colors.inkSoft),
          ),
        ],
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/ticket_words.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/features/support/application/conversation_controller.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';
import 'package:imei_hub/features/support/domain/ticket_chat.dart';

/// The live link is lost, and is being made again.
const _reconnecting = 'Reconnecting…';

TicketChat? _chatOf(ConversationState state) => switch (state) {
  ConversationReady(:final chat) => chat,
  _ => null,
};

/// The bar over a conversation: its number, who answers and where it stands. A tap on it tells the rest about the ticket.
class TicketBar extends ConsumerWidget {
  const TicketBar(this.access, {super.key});

  /// Without the bar of the phone. Large text makes it higher.
  static const height = 64.0;

  final TicketAccess access;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final (:number, :status, :link) = ref.watch(
      conversationProvider(access).select((state) {
        final chat = _chatOf(state);
        return (number: chat?.ticket.number, status: chat?.conversation.status, link: chat?.link);
      }),
    );
    final lost = link == LinkStatus.lost;
    final small = AppType.caption.copyWith(color: lost ? colors.warning : colors.inkFaint);
    final title = Heading.page(
      Text(
        number == null ? 'Ticket' : 'Ticket $number',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: AppType.heading.copyWith(color: colors.ink),
      ),
    );
    final who = Semantics(
      liveRegion: lost,
      child: Text(lost ? _reconnecting : supportName, style: small),
    );
    final badge = status == null ? null : ticketBadge(status);
    // Beside a large text the badge would leave no room for the number. Under it the badge takes the place of who answers, but not
    // that of a lost link.
    final below = context.largeText;
    final words = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48, minWidth: double.infinity),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: below ? 3 : 0,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          title,
          Wrap(
            spacing: 5,
            runSpacing: 3,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (below) ?badge,
              if (!below || badge == null || lost) who,
              if (number != null) AppIcon(LucideIcons.info, size: 13, color: small.color, label: 'Details'),
            ],
          ),
        ],
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.over,
        border: Border(bottom: BorderSide(color: colors.navigationLine)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(4, MediaQuery.paddingOf(context).top, 16, below ? 6 : 0),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: height),
          child: Row(
            spacing: 4,
            children: [
              AppIconButton(
                LucideIcons.arrowLeft,
                label: 'Back',
                size: 24,
                color: colors.ink,
                onTap: () => unawaited(Navigator.maybePop(context)),
              ),
              Expanded(
                child: number == null
                    ? words
                    : Pressable(
                        onTap: () => unawaited(_showInfo(context)),
                        radius: BorderRadius.circular(12),
                        child: words,
                      ),
              ),
              if (!context.largeText) ?badge,
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showInfo(BuildContext context) =>
      showSheet<void>(context, label: 'Ticket information', builder: (_) => _TicketInfo(access));
}

/// What is known about a ticket beside its messages. It follows the ticket while it is open, and closes when the ticket is put
/// away because somebody signed in or out.
class _TicketInfo extends ConsumerWidget {
  const _TicketInfo(this.access);

  final TicketAccess access;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chat = ref.watch(conversationProvider(access).select(_chatOf));
    if (chat == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && (ModalRoute.isCurrentOf(context) ?? false)) Navigator.pop(context);
      });
      return const SizedBox(width: double.infinity);
    }
    final TicketChat(:ticket, :conversation, :order, :link) = chat;
    final rows = [
      ('Ticket', ticket.number),
      ('Status', ticketStatusWords(conversation.status)?.$1),
      ('Topic', ticketTopicText(ticket.category)),
      ('Related order', order?.reference),
      ('Created', formatDateTime(ticket.createdAt)),
      ('Last update', formatDateTime(conversation.updatedAt)),
      (
        'Resolved',
        switch (conversation.resolvedAt) {
          final moment? => formatDateTime(moment),
          null => null,
        },
      ),
      (
        'Live updates',
        switch (link) {
          LinkStatus.idle => null,
          LinkStatus.live => 'Connected',
          LinkStatus.lost => _reconnecting,
        },
      ),
    ];
    return SheetMessage(
      title: ticket.subject,
      actions: const [],
      child: RowGroup(
        children: [
          for (final (name, value) in rows)
            if (value != null)
              Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: ValueRow(name, value)),
        ],
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/features/support/application/conversation_controller.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';
import 'package:imei_hub/features/support/domain/ticket_chat.dart';
import 'package:imei_hub/features/support/presentation/ticket_words.dart';

TicketChat? _chatOf(ConversationState state) => switch (state) {
  ConversationReady(:final chat) => chat,
  _ => null,
};

/// The bar over a conversation: its number, who answers and where it stands. A tap on it tells the rest about the ticket.
class TicketBar extends ConsumerWidget {
  const TicketBar(this.access, {super.key});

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
    final title = Semantics(
      header: true,
      namesRoute: true,
      child: Text(
        number == null ? 'Ticket' : 'Ticket $number',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: AppType.heading.copyWith(color: colors.ink),
      ),
    );
    final who = Semantics(
      liveRegion: lost,
      child: Text(lost ? linkWords(LinkStatus.lost)! : supportName, style: small),
    );
    final badge = switch (status == null ? null : statusWords(status)) {
      (final words, final tone) => StateBadge(words, tone: tone),
      null => null,
    };
    // Beside a large text the badge would leave no room for the number, and a third line none for the messages.
    final below = context.largeText && !lost;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.over,
        border: Border(bottom: BorderSide(color: colors.navigationLine)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(4, MediaQuery.paddingOf(context).top, 16, below ? 6 : 0),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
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
                child: Pressable(
                  onTap: number == null ? null : () => unawaited(_showInfo(context)),
                  button: number != null,
                  radius: BorderRadius.circular(12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48, minWidth: double.infinity),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: below ? 3 : 0,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        title,
                        Row(
                          spacing: 5,
                          children: [
                            Flexible(child: below && badge != null ? badge : who),
                            if (number != null)
                              AppIcon(LucideIcons.info, size: 13, color: small.color, label: 'Details'),
                          ],
                        ),
                      ],
                    ),
                  ),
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

/// What is known about a ticket beside its messages. It follows the ticket while it is open.
class _TicketInfo extends ConsumerWidget {
  const _TicketInfo(this.access);

  final TicketAccess access;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chat = ref.watch(conversationProvider(access).select(_chatOf));
    // Somebody signed in or out: nothing of the ticket is kept.
    if (chat == null) return const SizedBox(height: 120, width: double.infinity);
    final TicketChat(:ticket, :conversation, :order, :link) = chat;
    final rows = [
      ('Ticket', ticket.number),
      ('Status', statusWords(conversation.status)?.$1),
      ('Topic', topicWords(ticket.category)),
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
      ('Live updates', linkWords(link)),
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

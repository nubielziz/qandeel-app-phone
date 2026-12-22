import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/common/ticket_words.dart';
import 'package:imei_hub/app/ui/common/times.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';
import 'package:imei_hub/features/support/presentation/ticket_files.dart';
import 'package:intl/intl.dart' show Bidi;

/// One message: the person's on the right in blue, the team's on the left beside the mark of the shop.
class TicketBubble extends StatelessWidget {
  const TicketBubble(
    this.message, {
    required this.access,
    required this.ends,
    super.key,
    this.receipt,
    this.isNew = false,
  });

  final TicketMessage message;
  final TicketAccess access;

  /// Whether the next message is of somebody else: the mark stands beside the last one of a group only.
  final bool ends;

  /// "Seen" or "Sent", under the person's last message only.
  final String? receipt;

  /// It came while the conversation was open, so it is read out.
  final bool isNew;

  static const _corner = Radius.circular(18);
  static const _tip = Radius.circular(6);
  static const _markRoom = _Mark.size + 8;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final mine = message.from == MessageSender.you;
    final ink = mine ? AppColors.onPrimary : colors.ink;
    final receipt = this.receipt == null ? '' : '${this.receipt}, ';
    final bubble = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: mine ? colors.primary : colors.surface,
        borderRadius: BorderRadius.only(
          topLeft: _corner,
          topRight: _corner,
          bottomLeft: mine ? _corner : _tip,
          bottomRight: mine ? _tip : _corner,
        ),
        boxShadow: mine ? null : [BoxShadow(color: colors.line, spreadRadius: 1)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          if (message.body.isNotEmpty)
            Text(
              message.body,
              // People also write in Arabic: a message stands as its own first letter asks for.
              textDirection: Bidi.startsWithRtl(message.body) ? TextDirection.rtl : TextDirection.ltr,
              style: AppType.body.copyWith(color: ink),
            ),
          for (final file in message.attachments) TicketFileRow((access: access, file: file), key: ValueKey(file.id)),
        ],
      ),
    );
    return Semantics(
      container: true,
      liveRegion: isNew,
      label: mine ? 'You' : supportName,
      child: LayoutBuilder(
        builder: (context, room) => Row(
          mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!mine) ...[
              SizedBox(width: _Mark.size, child: ends ? const _Mark() : null),
              const SizedBox(width: _markRoom - _Mark.size),
            ],
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: _widest(context, room.maxWidth, mine: mine)),
              child: Column(
                crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  bubble,
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      '$receipt${clockTime(message.createdAt)}',
                      semanticsLabel: '$receipt${formatDateTime(message.createdAt)}',
                      style: AppType.caption.copyWith(color: colors.inkFaint),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A side stays free, by which one sees whose message it is; large text gets all the room.
  static double _widest(BuildContext context, double room, {required bool mine}) {
    final beside = mine ? 0.0 : _markRoom;
    if (context.largeText) return room - beside;
    return math.min(math.max(mine ? 308 : 322, room * 0.7), room) - beside;
  }
}

/// The mark of the shop beside what the team wrote.
class _Mark extends StatelessWidget {
  const _Mark();

  static const size = 30.0;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: context.colors.stage,
      shape: BoxShape.circle,
      border: Border.all(color: context.colors.stageLine),
    ),
    child: Image.asset('assets/images/logo-mark-inverse.webp', width: 22, height: 16.5, excludeFromSemantics: true),
  );
}

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/new_row.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/plate.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/features/orders/application/merchant_order_controllers.dart';
import 'package:imei_hub/features/support/application/conversation_controller.dart';
import 'package:imei_hub/features/support/domain/conversation.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';
import 'package:imei_hub/features/support/domain/ticket_chat.dart';
import 'package:imei_hub/features/support/presentation/ticket_bubble.dart';
import 'package:imei_hub/features/support/presentation/ticket_words.dart';
import 'package:material_ui/material_ui.dart';

/// The messages of an open ticket, the newest at the lower edge, and the order they are about above them.
///
/// Whoever reads the end stays there when a message comes. Whoever reads further up keeps the place, and a pill leads down.
class TicketMessages extends ConsumerStatefulWidget {
  const TicketMessages(this.access, {super.key});

  final TicketAccess access;

  @override
  ConsumerState<TicketMessages> createState() => _TicketMessagesState();
}

class _TicketMessagesState extends ConsumerState<TicketMessages> {
  /// This close to the end counts as being there.
  static const _near = 40.0;

  late final ScrollController _scroll = ScrollController()..addListener(_look);

  /// The last message when the ticket opened: what is newer comes in as a new row.
  int? _openedWith;

  /// The last message that was drawn while the end was on screen.
  int _seen = 0;
  bool _atEnd = true;
  bool _returning = false;
  ({bool onScreen, int last})? _reported;

  static Conversation? _conversationOf(ConversationState state) => switch (state) {
    ConversationReady(:final chat) => chat.conversation,
    _ => null,
  };

  void _look() {
    final atEnd = _scroll.offset <= _near;
    if (atEnd != _atEnd) setState(() => _atEnd = atEnd);
  }

  void _onLast(TicketMessage? before, TicketMessage? last) {
    if (last == null || last.id == before?.id) return;
    if (_atEnd || last.from == MessageSender.you) WidgetsBinding.instance.addPostFrameCallback((_) => _toEnd());
  }

  Future<void> _toEnd() async {
    if (!mounted || !_scroll.hasClients || _scroll.offset <= 0) return;
    if (context.stillMotion) return _scroll.jumpTo(0);
    _returning = true;
    await _scroll.animateTo(0, duration: Motion.enter, curve: Motion.enterCurve);
    _returning = false;
  }

  /// Says which message stands at the end once it is drawn: only then does it count as seen.
  void _report(int last) {
    final report = (onScreen: _atEnd && (ModalRoute.isCurrentOf(context) ?? true), last: last);
    if (report == _reported) return;
    _reported = report;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(conversationProvider(widget.access).notifier)
          .seeEnd(onScreen: report.onScreen, lastMessageId: report.last);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = conversationProvider(widget.access);
    final conversation = ref.watch(provider.select(_conversationOf));
    ref.listen<TicketMessage?>(provider.select((state) => _conversationOf(state)?.messages.lastOrNull), _onLast);
    if (conversation == null) return const SizedBox.shrink();
    final messages = conversation.messages;
    final last = messages.lastOrNull?.id ?? 0;
    _openedWith ??= last;
    if (_atEnd) _seen = last;
    _report(last);
    final news = messages.where((message) => message.id > _seen && message.from != MessageSender.you).length;
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        LayoutBuilder(
          builder: (context, room) => CustomScrollView(
            controller: _scroll,
            reverse: true,
            physics: _KeepsPlace(() => _atEnd || _returning),
            slivers: [
              SliverToBoxAdapter(
                child: ConstrainedBox(
                  // A short conversation begins at the top.
                  constraints: BoxConstraints(minHeight: room.maxHeight),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(AppPage.side, 14, AppPage.side, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _RelatedOrder(widget.access),
                          SelectionArea(child: _rows(conversation)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Positioned(bottom: 10, child: _NewsPill(news, onTap: () => unawaited(_toEnd()))),
      ],
    );
  }

  /// Every row is there from the start: only so is it known how far the others move when one comes.
  Widget _rows(Conversation conversation) {
    final messages = conversation.messages;
    final receipt = conversation.receipt;
    final now = ref.read(clockProvider)();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, message) in messages.indexed)
          NewRow(
            key: ValueKey(message.id),
            isNew: message.id > _openedWith!,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (index > 0) const SizedBox(height: 14),
                if (_dayAbove(messages, index, now) case final day?) ...[_DayLine(day), const SizedBox(height: 14)],
                TicketBubble(
                  message,
                  access: widget.access,
                  ends: messages.elementAtOrNull(index + 1)?.from != message.from,
                  receipt: receipt?.messageId != message.id
                      ? null
                      : receipt!.seen
                      ? 'Seen'
                      : 'Sent',
                  isNew: message.id > _openedWith!,
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// The day a message begins. A conversation that began today needs no line for it.
  static String? _dayAbove(List<TicketMessage> messages, int index, DateTime now) {
    final day = dayOf(messages[index].createdAt, now: now);
    final before = index == 0 ? dayOf(now, now: now) : dayOf(messages[index - 1].createdAt, now: now);
    return day == before ? null : day;
  }
}

/// Holds what is being read in its place while messages come in under it, unless [follows] says that the end is being read.
class _KeepsPlace extends ScrollPhysics {
  const _KeepsPlace(this.follows, {super.parent});

  final ValueGetter<bool> follows;

  @override
  _KeepsPlace applyTo(ScrollPhysics? ancestor) => _KeepsPlace(follows, parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    final place = super.adjustPositionForNewDimensions(
      oldPosition: oldPosition,
      newPosition: newPosition,
      isScrolling: isScrolling,
      velocity: velocity,
    );
    // The list is measured from its end: what comes in there moves everything else away from it.
    return follows() ? place : place + _heightOf(newPosition) - _heightOf(oldPosition);
  }

  static double _heightOf(ScrollMetrics position) => position.maxScrollExtent + position.viewportDimension;
}

/// The order a ticket is about. A merchant's leads to its page and names its service; of a customer's only the number is known.
class _RelatedOrder extends ConsumerWidget {
  const _RelatedOrder(this.access);

  static const _picture = 42.0;

  final TicketAccess access;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final (order, id) = ref.watch(
      conversationProvider(access).select(
        (state) => switch (state) {
          ConversationReady(:final chat) => (chat.order, chat.ticket.orderId),
          _ => (null, null),
        },
      ),
    );
    if (order == null || id == null) return const SizedBox.shrink();
    final page = order.page;
    final read = page == null ? null : ref.watch(merchantOrderProvider(id));
    final known = read?.value?.order;
    final art = known == null ? null : ServiceArt(type: known.serviceType, title: known.serviceName);
    const name = AppType.smallStrong;
    final card = Surface(
      radius: 18,
      shadow: [BoxShadow(color: colors.line, spreadRadius: 1)],
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      child: Row(
        children: [
          if (art == null)
            const IconTile(LucideIcons.receipt, size: _picture, round: false)
          else
            Plate(
              size: _picture,
              line: true,
              fills: art.fills,
              child: art.picture(width: _picture),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  page == null ? 'Related order' : 'Related order ${order.reference}',
                  style: AppType.caption.copyWith(color: colors.inkFaint),
                ),
                if (known != null || page == null)
                  Text(
                    known?.serviceName ?? order.reference,
                    maxLines: context.largeText ? 3 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: name,
                  )
                else if (read?.hasError ?? false)
                  const Text('Open the order', style: name)
                else
                  SizedBox(
                    height: context.lineOf(name),
                    child: const Align(alignment: Alignment.centerLeft, child: Bone(width: 180)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: page == null
          ? card
          : Pressable(onTap: () => Go.of(context).to(page), radius: BorderRadius.circular(18), child: card),
    );
  }
}

/// The day of the messages under it.
class _DayLine extends StatelessWidget {
  const _DayLine(this.day);

  final String day;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final line = Expanded(
      child: ColoredBox(color: colors.line, child: const SizedBox(height: 1)),
    );
    return Row(
      spacing: 14,
      children: [
        line,
        Text(day, style: AppType.caption.copyWith(color: colors.inkFaint)),
        line,
      ],
    );
  }
}

/// Says that support wrote while the person was reading further up, and leads there.
class _NewsPill extends StatelessWidget {
  const _NewsPill(this.count, {required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.motion(Motion.enter),
    reverseDuration: context.motion(Motion.exit),
    switchInCurve: Motion.enterCurve,
    switchOutCurve: Motion.exitBackCurve,
    transitionBuilder: (child, shown) => FadeTransition(
      opacity: shown,
      child: AnimatedBuilder(
        animation: shown,
        builder: (context, child) =>
            Transform.translate(offset: Offset(0, Motion.rise * (1 - shown.value)), child: child),
        child: child,
      ),
    ),
    child: count == 0
        ? const SizedBox.shrink()
        : Semantics(
            liveRegion: true,
            container: true,
            child: Pressable(
              onTap: onTap,
              radius: BorderRadius.circular(24),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.fromLTRB(18, 8, 14, 8),
                decoration: BoxDecoration(
                  color: context.colors.notice,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: context.colors.floatShadow,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      count == 1 ? 'New message' : '$count new messages',
                      style: AppType.segment.copyWith(color: context.colors.onNotice),
                    ),
                    const SizedBox(width: 6),
                    AppIcon(LucideIcons.chevronDown, size: 18, color: context.colors.onNotice),
                  ],
                ),
              ),
            ),
          ),
  );
}

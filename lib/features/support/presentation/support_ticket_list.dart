import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/support/application/ticket_list_controllers.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';

/// The word of each state a ticket can be in, and its colour.
const _states = {
  TicketStatus.newTicket: ('New', Tone.accent),
  TicketStatus.open: ('In progress', Tone.warning),
  TicketStatus.pending: ('Awaiting reply', Tone.quiet),
  TicketStatus.resolved: ('Resolved', Tone.success),
};

/// The tickets of the signed-in account, newest activity first.
class AccountTickets extends ConsumerWidget {
  const AccountTickets({super.key});

  Future<void> _filter(BuildContext context, WidgetRef ref, TicketStatus? shown) async {
    // In a record, because "all of them" is a choice and a closed sheet is none.
    final chosen = await showChoiceSheet<(TicketStatus?,)>(
      context,
      title: 'Show tickets',
      choices: [
        for (final status in [null, ..._states.keys]) (value: (status,), label: _filterName(status)),
      ],
      chosen: (shown,),
    );
    if (chosen case (final status,)) ref.read(ticketStatusFilterProvider.notifier).show({?status});
  }

  static String _filterName(TicketStatus? shown) => _states[shown]?.$1 ?? 'All tickets';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = ref.watch(ticketStatusFilterProvider).singleOrNull;
    final tickets = ref.watch(ticketListProvider);
    final list = ref.read(ticketListProvider.notifier);
    final filter = LinkButton(
      _filterName(shown),
      icon: LucideIcons.chevronDown,
      onTap: () => unawaited(_filter(context, ref, shown)),
    );
    return _Section(
      end: shown != null || (tickets.value?.items.isNotEmpty ?? false) ? filter : null,
      child: Loaded(
        tickets,
        waiting: const _RowBones(),
        onRetry: () => unawaited(list.refresh()),
        failure: (failure) => _NotLoaded(failure, onRetry: () => unawaited(list.refresh())),
        builder: (tickets) => switch (tickets.items) {
          [] when shown == null => const SupportNote(
            icon: LucideIcons.inbox,
            title: 'You have no tickets yet',
            text: 'Open a ticket and our team will answer here.',
          ),
          [] => SupportNote(
            icon: LucideIcons.inbox,
            title: 'No tickets here',
            text: 'None of your tickets has this state.',
            action: ('Show all tickets', () => ref.read(ticketStatusFilterProvider.notifier).show(const {})),
          ),
          final rows => Column(
            children: [
              Arrivals(
                key: ValueKey(shown),
                count: rows.length,
                child: RowGroup(
                  children: [
                    for (final (index, row) in rows.indexed)
                      Arrival(key: ValueKey(row.number), index: index, child: _TicketRow(row)),
                  ],
                ),
              ),
              ListEnd(tickets, onMore: () => unawaited(list.loadMore())),
            ],
          ),
        },
      ),
    );
  }
}

/// The tickets a visitor opened on this phone. The shop knows no list for them, so the app keeps the way back.
class VisitorTickets extends ConsumerWidget {
  const VisitorTickets({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(guestTicketListProvider);
    final tickets = list.value ?? const [];
    final now = ref.read(clockProvider)();
    return Column(
      children: [
        if (list.error case final failure? when !list.hasValue)
          _Section(child: _NotLoaded(failure, onRetry: () => ref.invalidate(guestTicketListProvider)))
        else if (tickets.isNotEmpty)
          _Section(
            child: RowGroup(
              children: [
                for (final ticket in tickets)
                  _Row(
                    title: 'Ticket ${ticket.label}',
                    note: 'Opened ${_sinceWhen(ticket.savedAt, now)}',
                    onTap: () => Go.of(context).to(AppDestination.guestTicket(ticket.token)),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 24),
        SupportNote(
          icon: LucideIcons.mail,
          title: 'Coming back later?',
          text: 'Use the link in your ticket email to read replies and answer. Signed in, you find your tickets here.',
          action: ('Sign in', () => Go.of(context).to(const AppDestination.signIn())),
        ),
      ],
    );
  }

  /// "Just now", "2 days ago" or "Nov 9, 2026", to stand after a verb.
  static String _sinceWhen(DateTime moment, DateTime now) {
    final words = formatRelativeTime(moment, now: now);
    if (words == formatDate(moment)) return 'on $words';
    return words == 'Just now' ? 'just now' : words;
  }
}

/// Why the tickets are not there, with a way to try again. The rest of the page still works.
class _NotLoaded extends StatelessWidget {
  const _NotLoaded(this.failure, {required this.onRetry});

  final Object failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final failure = this.failure is Failure ? this.failure as Failure : const InvalidResponseFailure();
    return SupportNote(
      icon: failure is NetworkFailure ? LucideIcons.wifiOff : LucideIcons.triangleAlert,
      title: 'Your tickets could not be loaded',
      text: failureText(failure),
      reference: failureReference(failure),
      action: ('Try again', onRetry),
    );
  }
}

/// "Your tickets" with what stands under it.
class _Section extends StatelessWidget {
  const _Section({required this.child, this.end});

  final Widget child;
  final Widget? end;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 13),
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(
              child: Semantics(header: true, child: const Text('Your tickets', style: AppType.heading)),
            ),
            if (end case final end?) ...[const SizedBox(width: 12), end],
          ],
        ),
      ),
      child,
    ],
  );
}

/// A ticket of the account: its subject, who wrote last, and where it stands.
class _TicketRow extends StatelessWidget {
  const _TicketRow(this.ticket);

  final TicketRow ticket;

  @override
  Widget build(BuildContext context) {
    final last = switch (ticket.lastMessageFrom) {
      _ when ticket.hasUnread => 'New reply',
      MessageSender.you => 'You wrote',
      MessageSender.support => 'Support replied',
      MessageSender.unknown || null => 'No messages yet',
    };
    return _Row(
      title: ticket.subject,
      note: '$last, ticket ${ticket.number}',
      isNews: ticket.hasUnread,
      badge: switch (_states[ticket.status]) {
        (final word, final tone) => StateBadge(word, tone: tone),
        null => null,
      },
      onTap: () => Go.of(context).to(switch (ticket.access) {
        TicketByToken(:final token) => AppDestination.guestTicket(token),
        TicketById(:final id) => AppDestination.ticket(id),
      }),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.title, required this.note, required this.onTap, this.isNews = false, this.badge});

  final String title;
  final String note;

  /// Whether [note] is something the person has not seen yet.
  final bool isNews;
  final Widget? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final large = context.largeText;
    return Pressable(
      onTap: onTap,
      row: true,
      radius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 76),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 3,
                  children: [
                    Text(
                      title,
                      maxLines: large ? null : 1,
                      overflow: large ? null : TextOverflow.ellipsis,
                      style: AppType.bodyStrong,
                    ),
                    Text(
                      note,
                      style: isNews
                          ? AppType.smallStrong.copyWith(color: colors.accentInk)
                          : AppType.small.copyWith(color: colors.inkFaint),
                    ),
                    // Beside a large text it would leave no room for the title.
                    if (large) ?badge,
                  ],
                ),
              ),
              if (badge case final badge? when !large) ...[const SizedBox(width: 12), badge],
            ],
          ),
        ),
      ),
    );
  }
}

/// The shape of three tickets while they are read.
class _RowBones extends StatelessWidget {
  const _RowBones();

  @override
  Widget build(BuildContext context) => const Breathing(
    label: 'Loading your tickets',
    child: RowGroup(children: [_RowBone(196), _RowBone(214), _RowBone(172)]),
  );
}

class _RowBone extends StatelessWidget {
  const _RowBone(this.width);

  final double width;

  @override
  Widget build(BuildContext context) => Container(
    height: 76,
    padding: const EdgeInsets.symmetric(horizontal: 14),
    child: Row(
      children: [
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Bone(width: width),
              const SizedBox(height: 11),
              const Bone(width: 132, height: 10),
            ],
          ),
        ),
        const SizedBox(width: 12),
        const Bone(width: 74, height: 24),
      ],
    ),
  );
}

/// Says on a quiet card why there is nothing to see in this part of the page, and what helps.
class SupportNote extends StatelessWidget {
  const SupportNote({
    required this.icon,
    required this.title,
    required this.text,
    super.key,
    this.reference,
    this.action,
  });

  final LucideIcon icon;
  final String title;
  final String text;

  /// The small print for the support, when the shop gave one.
  final String? reference;
  final (String, VoidCallback)? action;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Surface(
      // The link at the end brings its own room.
      padding: EdgeInsets.fromLTRB(16, 16, 16, action == null ? 16 : 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(icon, size: 42, iconSize: 20, round: false),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppType.bodyStrong),
                const SizedBox(height: 2),
                Text(text, style: AppType.small.copyWith(color: colors.inkSoft)),
                if (reference case final reference?) ...[
                  const SizedBox(height: 3),
                  Text(reference, style: AppType.caption.copyWith(color: colors.inkFaint)),
                ],
                if (action case (final label, final onTap)) LinkButton(label, onTap: onTap),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/common/ticket_words.dart';
import 'package:imei_hub/app/ui/common/times.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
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
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/support/application/ticket_list_controllers.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';

/// The tickets of the signed-in account, newest activity first.
class AccountTickets extends ConsumerWidget {
  const AccountTickets({super.key});

  Future<void> _filter(BuildContext context, WidgetRef ref, TicketStatus? shown) async {
    // In a record, because "all of them" is a choice and a closed sheet is none.
    final chosen = await showChoiceSheet<(TicketStatus?,)>(
      context,
      title: 'Show tickets',
      choices: [
        (value: (null,), label: _filterName(null)),
        for (final status in TicketStatus.values)
          if (status != TicketStatus.unknown) (value: (status,), label: _filterName(status)),
      ],
      chosen: (shown,),
    );
    if (!context.mounted) return;
    if (chosen case (final status,)) ref.read(ticketStatusFilterProvider.notifier).show({?status});
  }

  Future<void> _readAgain(BuildContext context, WidgetRef ref) =>
      refreshOrTell(context, ref.read(ticketListProvider.notifier).refresh);

  static String _filterName(TicketStatus? shown) =>
      (shown == null ? null : ticketStatusWords(shown)?.$1) ?? 'All tickets';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = ref.watch(ticketStatusFilterProvider).singleOrNull;
    final tickets = ref.watch(ticketListProvider);
    final filter = LinkButton(
      _filterName(shown),
      icon: LucideIcons.chevronDown,
      onTap: () => unawaited(_filter(context, ref, shown)),
    );
    return SupportSection(
      'Your tickets',
      end: shown != null || (tickets.value?.items.isNotEmpty ?? false) ? filter : null,
      child: Loaded(
        tickets,
        waiting: const _RowBones(),
        onRetry: () => _readAgain(context, ref),
        failure: (failure) => _NotLoaded(failure, onRetry: () => _readAgain(context, ref)),
        builder: (tickets) => switch (tickets.items) {
          [] when shown == null => const _Note(
            icon: LucideIcons.inbox,
            title: 'You have no tickets yet',
            text: 'Open a ticket and our team will answer here.',
          ),
          [] => _Note(
            icon: LucideIcons.inbox,
            title: 'No tickets here',
            text: 'None of your tickets has this state.',
            action: LinkButton(
              'Show all tickets',
              onTap: () => ref.read(ticketStatusFilterProvider.notifier).show(const {}),
            ),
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
              ListEnd(tickets, onMore: ref.read(ticketListProvider.notifier).loadMore),
            ],
          ),
        },
      ),
    );
  }
}

/// The place of the tickets while the account they belong to cannot be read. It is still on the phone: another try brings it back.
class UnreachableTickets extends ConsumerWidget {
  const UnreachableTickets(this.failure, {super.key});

  final Failure failure;

  Future<Failure?> _restore(BuildContext context, WidgetRef ref) async {
    await ref.read(sessionControllerProvider.notifier).restore();
    if (!context.mounted) return null;
    return switch (ref.read(sessionControllerProvider)) {
      SessionUnreachable(:final failure) => failure,
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => SupportSection(
    'Your tickets',
    child: _NotLoaded(failure, onRetry: () => refreshOrTell(context, () => _restore(context, ref))),
  );
}

/// The tickets a visitor opened on this phone. The shop knows no list for them, so the app keeps the way back.
class VisitorTickets extends ConsumerWidget {
  const VisitorTickets({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(guestTicketListProvider);
    final tickets = list.value ?? const [];
    return Column(
      children: [
        if (list.error case final failure? when !list.hasValue)
          SupportSection(
            'Your tickets',
            child: _NotLoaded(failure, onRetry: () => ref.invalidate(guestTicketListProvider)),
          )
        else if (tickets.isNotEmpty)
          SupportSection(
            'Your tickets',
            child: RowGroup(
              children: [
                for (final ticket in tickets)
                  _Row(
                    title: 'Ticket ${ticket.label}',
                    note: 'Opened on ${formatDate(ticket.savedAt)}',
                    onTap: () => Go.of(context).to(AppDestination.guestTicket(ticket.token)),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 24),
        _Note(
          icon: LucideIcons.mail,
          title: 'Coming back later?',
          text: 'Use the link in your ticket email to read replies and answer. Signed in, you find your tickets here.',
          action: LinkButton(
            'Sign in',
            icon: LucideIcons.arrowRight,
            onTap: () => Go.of(context).to(const AppDestination.signIn()),
          ),
        ),
      ],
    );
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
    return _Note(
      icon: failure is NetworkFailure ? LucideIcons.wifiOff : LucideIcons.triangleAlert,
      title: 'We could not load your tickets',
      text: failureText(failure),
      reference: failureReference(failure),
      action: LinkButton('Try again', onTap: onRetry),
    );
  }
}

/// A part of the page under its heading. The link at the [end] of the heading goes under it when a large text needs the line.
class SupportSection extends StatelessWidget {
  const SupportSection(this.title, {required this.child, super.key, this.end});

  final String title;
  final Widget child;
  final Widget? end;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 12),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [
          Padding(
            // As high as the link: what is under it stays when the link comes.
            padding: const EdgeInsets.only(top: 12, bottom: 10),
            child: Heading(Text(title, style: AppType.heading)),
          ),
          ?end,
        ],
      ),
      child,
    ],
  );
}

/// A ticket of the account: its subject, who wrote last and on which day, and where it stands.
class _TicketRow extends ConsumerWidget {
  const _TicketRow(this.ticket);

  final TicketRow ticket;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final last = switch (ticket.lastMessageFrom) {
      _ when ticket.hasUnread => 'New reply',
      MessageSender.you => 'You wrote',
      MessageSender.support => 'Support replied',
      MessageSender.unknown || null => 'No messages yet',
    };
    return _Row(
      title: ticket.subject,
      news: last,
      isNew: ticket.hasUnread,
      note: '${ticket.number} · ${dayWord(ticket.activityAt, now: ref.watch(clockProvider)())}',
      badge: ticketBadge(ticket.status),
      onTap: () => Go.of(context).to(switch (ticket.access) {
        TicketByToken(:final token) => AppDestination.guestTicket(token),
        TicketById(:final id) => AppDestination.ticket(id),
      }),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.title, required this.note, required this.onTap, this.news, this.isNew = false, this.badge});

  final String title;
  final String note;

  /// What happened last, on a line of its own, and whether the person has not seen it yet.
  final String? news;
  final bool isNew;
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
      child: _RowFrame(
        title: Text(
          title,
          maxLines: large ? null : 1,
          overflow: large ? null : TextOverflow.ellipsis,
          style: AppType.bodyStrong,
        ),
        lines: [
          if (news case final news?)
            Text(
              news,
              style: isNew
                  ? AppType.smallStrong.copyWith(color: colors.accentInk)
                  : AppType.small.copyWith(color: colors.inkSoft),
            ),
          Text(note, style: AppType.small.copyWith(color: colors.inkFaint)),
        ],
        badge: badge,
      ),
    );
  }
}

/// The places of a row's parts, the same for a ticket and for its grey shape.
class _RowFrame extends StatelessWidget {
  const _RowFrame({required this.title, required this.lines, required this.badge});

  final Widget title;

  /// The small lines under the title.
  final List<Widget> lines;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final large = context.largeText;
    return ConstrainedBox(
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
                  title,
                  ...lines,
                  // Beside a large text it would leave no room for the title.
                  if (large) ?badge,
                ],
              ),
            ),
            if (badge case final badge? when !large) ...[const SizedBox(width: 12), badge],
          ],
        ),
      ),
    );
  }
}

/// The shape of three tickets while they are read.
class _RowBones extends StatelessWidget {
  const _RowBones();

  @override
  Widget build(BuildContext context) => Breathing(
    label: 'Loading your tickets',
    child: RowGroup(
      children: [
        for (final width in const [196.0, 214.0, 172.0])
          _RowFrame(
            title: _line(context, AppType.bodyStrong, Bone(width: width)),
            lines: [
              for (final width in const [104.0, 132.0]) _line(context, AppType.small, Bone(width: width, height: 10)),
            ],
            badge: const Bone(width: 74, height: 24),
          ),
      ],
    ),
  );

  /// A grey line as high as a line of text.
  static Widget _line(BuildContext context, TextStyle style, Widget bone) => SizedBox(
    height: context.lineOf(style),
    child: Align(alignment: Alignment.centerLeft, child: bone),
  );
}

/// Says on a quiet card why there is nothing to see in this part of the page, and what helps.
class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.title, required this.text, this.reference, this.action});

  final LucideIcon icon;
  final String title;
  final String text;

  /// The small print for the support, when the shop gave one.
  final String? reference;

  /// The link that helps.
  final Widget? action;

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
                ?action,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

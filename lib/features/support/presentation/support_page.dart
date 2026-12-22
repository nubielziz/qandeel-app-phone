import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:imei_hub/features/shop/domain/contact_link.dart';
import 'package:imei_hub/features/support/application/ticket_list_controllers.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/presentation/guest_ticket_form_page.dart';
import 'package:imei_hub/features/support/presentation/new_ticket_page.dart';
import 'package:imei_hub/features/support/presentation/support_ticket_list.dart';
import 'package:imei_hub/features/support/presentation/support_topics.dart';
import 'package:material_ui/material_ui.dart';

/// Where a person asks for help: the topics that start a ticket, the tickets so far, and the shop's other contacts.
class SupportPage extends ConsumerWidget {
  const SupportPage({super.key, this.order});

  /// The tracking token or the address of the order the person came from. It goes into the ticket and is never shown.
  final String? order;

  void _write(BuildContext context, WidgetRef ref, {TicketCategory? topic}) {
    final signedIn = ref.read(accountProvider) != null;
    unawaited(
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => signedIn
              ? NewTicketPage(orderLink: order, topic: topic)
              : GuestTicketFormPage(order: order, topic: topic),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn = ref.watch(accountProvider) != null;
    final contact = ref.watch(shopConfigProvider).value?.contact ?? const [];
    final content = SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(AppPage.side, 6, AppPage.side, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              'What happened?',
              // A larger one would leave its question mark alone on a line of a small phone.
              textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.8),
              style: AppType.largeTitle,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            signedIn ? 'Pick a topic. Our team answers here.' : 'Pick a topic. Our team answers by email.',
            style: AppType.body.copyWith(color: context.colors.inkSoft),
          ),
          const SizedBox(height: 16),
          TopicTiles(onTap: (topic) => _write(context, ref, topic: topic)),
          if (signedIn) const AccountTickets() else const VisitorTickets(),
          if (contact.isNotEmpty) _Contact(contact),
        ],
      ),
    );
    return AppPage(
      bar: const TopBar('Support'),
      bottom: BottomBar(
        child: AppButton('New ticket', icon: LucideIcons.plus, onTap: () => _write(context, ref)),
      ),
      child: signedIn
          ? PullToRefresh(
              onRefresh: () => refreshOrTell(context, ref.read(ticketListProvider.notifier).refresh),
              child: LoadsMore(
                onMore: () => unawaited(ref.read(ticketListProvider.notifier).loadMore()),
                child: content,
              ),
            )
          : content,
    );
  }
}

/// The other ways to reach the shop, as its staff gave them.
class _Contact extends ConsumerWidget {
  const _Contact(this.links);

  final List<ContactLink> links;

  Future<void> _open(BuildContext context, WidgetRef ref, Uri address) async {
    final notices = NoticeHost.of(context);
    if (await ref.read(externalLauncherProvider).openOutside(address)) return;
    notices.problem('No app on this phone opens this.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: const Text('Contact us', style: AppType.heading)),
        const SizedBox(height: 10),
        RowGroup(
          children: [
            for (final (:kind, :address, :text) in links)
              LinkRow(
                icon: switch (kind) {
                  ContactKind.telegram => LucideIcons.send,
                  ContactKind.facebook => LucideIcons.globe,
                  ContactKind.email => LucideIcons.mail,
                  ContactKind.phone => LucideIcons.smartphone,
                },
                title: switch (kind) {
                  ContactKind.telegram => 'Telegram',
                  ContactKind.facebook => 'Facebook',
                  ContactKind.email || ContactKind.phone => text,
                },
                onTap: () => unawaited(_open(context, ref, address)),
              ),
          ],
        ),
      ],
    ),
  );
}

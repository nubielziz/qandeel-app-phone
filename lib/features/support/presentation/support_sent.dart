import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/common/mail_sent.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/features/support/domain/ticket_forms.dart';

/// Says that a visitor's ticket arrived and where its link went: without an order the shop gives that link only by email.
class TicketSent extends StatelessWidget {
  const TicketSent(this.ticket, {required this.onAnother, super.key});

  final SentTicket ticket;

  /// Opens the form again.
  final VoidCallback onAnother;

  @override
  Widget build(BuildContext context) {
    final known = ticket.email.isNotEmpty;
    return Semantics(
      // It takes the place of the form without a new page.
      container: true,
      liveRegion: true,
      explicitChildNodes: true,
      child: MailSentPage(
        title: 'Ticket ${ticket.number} received',
        before: known
            ? 'We emailed a link to '
            : 'We emailed the link to follow this ticket to the address of your order.',
        address: ticket.email,
        after: known ? '. Use it to read our replies and answer.' : '',
        other: AppButton('Send another ticket', kind: ButtonKind.text, onTap: onAnother),
      ),
    );
  }
}

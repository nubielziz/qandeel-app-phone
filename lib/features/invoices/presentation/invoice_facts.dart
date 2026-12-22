import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/files.dart';
import 'package:imei_hub/app/ui/common/transfer_steps.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/features/files/application/files_controllers.dart';
import 'package:imei_hub/features/invoices/domain/invoice.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';

/// The newest payment of an invoice, which says how the last try went.
InvoicePayment? lastPaymentOf(InvoiceDetail detail) => detail.payments.isEmpty
    ? null
    : detail.payments.reduce((newest, payment) => payment.createdAt.isAfter(newest.createdAt) ? payment : newest);

/// What has to be paid, by which method, and how it stands.
class InvoiceHead extends StatelessWidget {
  const InvoiceHead(this.detail, {required this.method, required this.badge, super.key});

  final InvoiceDetail detail;

  /// What the account's list says about the method of the invoice.
  final PaymentMethod? method;
  final StateBadge badge;

  @override
  Widget build(BuildContext context) {
    final invoice = detail.invoice;
    final kind = switch (detail) {
      InvoiceDetail(paymentUrl: _?) => MethodKind.automatic,
      InvoiceDetail(instructions: _?) => MethodKind.manual,
      _ => method?.kind ?? MethodKind.unknown,
    };
    return PaymentHead(
      amount: invoice.total,
      line: switch (invoice.gatewayName) {
        final name? => methodLine(name, kind),
        null => switch (invoice.kind) {
          InvoiceKind.topup => 'Top-up',
          InvoiceKind.manual => 'Invoice from the shop',
          InvoiceKind.statement => 'Account statement',
          InvoiceKind.unknown => 'Invoice',
        },
      },
      badge: badge,
      methodId: invoice.gatewayId,
      type: lastPaymentOf(detail)?.methodType ?? (kind == MethodKind.manual ? MethodType.bank : MethodType.unknown),
    );
  }
}

/// What the head of an invoice does not say: its dates and, where they differ, the parts of its total. An open top-up without
/// a fee has nothing to add.
List<PaymentFact> invoiceFacts(BuildContext context, WidgetRef ref, Invoice invoice) {
  final open = invoice.status == InvoiceStatus.open;
  final divided = !invoice.fee.isZero || !invoice.taxAmount.isZero;
  return [
    // The title cuts a long number in a large text.
    if (context.largeText) (name: 'Number', value: invoice.number),
    if (invoice.description case final description? when description.isNotEmpty)
      (name: 'Description', value: description),
    if (!open) (name: 'Issued', value: formatDate(invoice.createdAt)),
    if (invoice.dueAt case final due? when open) (name: 'Pay until', value: formatDate(due)),
    if (divided) (name: 'Amount', value: moneyText(ref, invoice.amount)),
    if (!invoice.fee.isZero) (name: 'Fee', value: moneyText(ref, invoice.fee)),
    if (!invoice.taxAmount.isZero)
      (
        name: invoice.taxRate.isZero ? 'Tax' : 'Tax (${formatPercent(invoice.taxRate)})',
        value: moneyText(ref, invoice.taxAmount),
      ),
    if (invoice.kind == InvoiceKind.topup && invoice.status != InvoiceStatus.voided && (divided || !open))
      (name: open ? 'Will be added to your wallet' : 'Added to your wallet', value: moneyText(ref, invoice.netAmount)),
  ];
}

/// The payments of an invoice, with the receipt of each transfer.
class InvoicePayments extends StatelessWidget {
  const InvoicePayments(this.payments, {super.key});

  final List<InvoicePayment> payments;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionTitle('Payments'),
      RowGroup(children: [for (final payment in payments) _Payment(payment)]),
    ],
  );
}

class _Payment extends ConsumerWidget {
  const _Payment(this.payment);

  final InvoicePayment payment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final small = AppType.small.copyWith(color: colors.inkFaint);
    final method = switch (payment.methodType) {
      MethodType.bank => 'Bank transfer',
      MethodType.card => 'Card',
      MethodType.usdt => 'USDT',
      MethodType.wise => 'Wise',
      MethodType.unknown => 'Payment',
    };
    return Padding(
      // The button at the end brings its own room.
      padding: EdgeInsets.fromLTRB(16, 12, 16, payment.receiptFileId == null ? 12 : 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 4,
            children: [
              // As wide as the card, so that the badge stands at its end.
              const SizedBox(width: double.infinity),
              Text(moneyText(ref, payment.amount), style: AppType.bodyStrong.tabular),
              switch (payment.status) {
                PaymentStatus.pending => const StateBadge('In review', tone: Tone.accent, icon: LucideIcons.hourglass),
                PaymentStatus.approved => const StateBadge(
                  'Approved',
                  tone: Tone.success,
                  icon: LucideIcons.circleCheck,
                ),
                PaymentStatus.rejected => const StateBadge.rejected(),
                PaymentStatus.unknown => const StateBadge('Unknown', icon: LucideIcons.circleQuestionMark),
              },
            ],
          ),
          Text('$method, ${formatDateTime(payment.createdAt)}', style: small),
          if (payment.reference case final reference?) Text('Reference $reference', style: small),
          if (payment.receiptFileId case final file?) _Receipt(file),
        ],
      ),
    );
  }
}

/// Brings a file of the invoice and lets the person keep it.
Future<void> _download(BuildContext context, WidgetRef ref, int id) async {
  final notices = NoticeHost.of(context);
  final download = fileDownloadProvider(id);
  final file = await ref.read(download.notifier).download();
  if (!context.mounted) return;
  if (file != null) return saveFile(context, ref, file);
  if (ref.read(download).failure case final failure?) {
    notices.problem(failureText(failure));
    Haptics.refusal();
  }
}

class _Receipt extends ConsumerWidget {
  const _Receipt(this.file);

  final int file;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(fileDownloadProvider(file)).isRunning;
    return LinkButton(
      busy ? 'Loading the receipt' : 'Save the receipt',
      icon: LucideIcons.download,
      onTap: busy ? null : () => _download(context, ref, file),
    );
  }
}

/// The PDF of the invoice.
class InvoiceDocument extends ConsumerWidget {
  const InvoiceDocument(this.file, {super.key});

  final int file;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(fileDownloadProvider(file)).isRunning;
    return Surface(
      clips: true,
      child: LinkRow(
        icon: LucideIcons.fileDown,
        title: 'Invoice as PDF',
        note: busy ? 'Loading' : 'Save it on this phone',
        end: busy ? OrbitSpinner(size: 24, color: context.colors.accentInk) : null,
        onTap: busy ? null : () => _download(context, ref, file),
      ),
    );
  }
}

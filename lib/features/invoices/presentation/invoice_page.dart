import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/form_boxes.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/common/quiet_toasts.dart';
import 'package:imei_hub/app/ui/common/transfer_steps.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/files/application/files_controllers.dart';
import 'package:imei_hub/features/files/domain/file_rules.dart';
import 'package:imei_hub/features/invoices/application/invoices_controllers.dart';
import 'package:imei_hub/features/invoices/domain/invoice.dart';
import 'package:imei_hub/features/invoices/domain/invoice_rules.dart';
import 'package:imei_hub/features/invoices/presentation/invoice_facts.dart';
import 'package:imei_hub/features/invoices/presentation/invoice_transfer.dart';
import 'package:imei_hub/features/notifications/domain/notification_item.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:imei_hub/features/wallet/domain/return_check.dart';

/// What an invoice asks for now. Each has its own cards.
enum _Stage {
  transfer(OrbitStage.pending),
  online(OrbitStage.pending),
  unpayable(OrbitStage.pending),
  review(OrbitStage.processing),
  paid(OrbitStage.completed),
  voided(OrbitStage.rejected),
  unknown(OrbitStage.pending);

  const _Stage(this.ring);

  /// How far the payment is, as the ring around the picture of its method tells it.
  final OrbitStage ring;
}

/// One invoice of a merchant: how to pay it, what the shop says about the payment, and its papers.
class InvoicePage extends ConsumerStatefulWidget {
  const InvoicePage(this.id, {super.key});

  final int id;

  @override
  ConsumerState<InvoicePage> createState() => _InvoicePageState();
}

class _InvoicePageState extends ConsumerState<InvoicePage> {
  final _reference = TextEditingController();
  final _boxes = FormBoxes(const []);

  /// The method the person says they used, for an invoice that names none.
  int? _methodId;

  PaymentWatch _watch = PaymentWatch.off;
  Timer? _nextLook;
  late DateTime _watchedSince;

  late final UploadSlot _slot = (name: 'invoice-${widget.id}', use: FileUse.merchantReceipt);

  InvoiceController get _invoice => ref.read(invoiceProvider(widget.id).notifier);

  @override
  void dispose() {
    _nextLook?.cancel();
    _reference.dispose();
    _boxes.dispose();
    super.dispose();
  }

  Uri? get _paymentPage => ref.read(invoiceProvider(widget.id)).value?.paymentPage;

  /// Asks about an online payment again and again, for as long as a top-up is followed, until the invoice is no longer open.
  void _follow() {
    _watchedSince = ref.read(clockProvider)();
    setState(() => _watch = PaymentWatch.on);
    _lookLater();
  }

  void _lookLater([Failure? failed]) {
    _nextLook?.cancel();
    final wait = returnCheckDelay(const AwaitingPayment(), retryAfter: failed is ApiFailure ? failed.retryAfter : null);
    if (_paymentPage == null) {
      setState(() => _watch = PaymentWatch.off);
    } else if (ref.read(clockProvider)().difference(_watchedSince) + wait > returnCheckWindow) {
      setState(() => _watch = PaymentWatch.over);
    } else if (ref.read(appActiveProvider)) {
      _nextLook = Timer(wait, () async {
        final failed = await _invoice.refresh();
        if (mounted && _watch == PaymentWatch.on) _lookLater(failed);
      });
    }
  }

  /// The payment page hides the app: whoever comes back may have paid. Nothing is asked while the app is away, and the invoice
  /// reads itself again at the return.
  void _onActivity(bool active) {
    if (!active) return _nextLook?.cancel();
    if (_paymentPage != null) _follow();
  }

  Future<void> _check() async {
    await _refresh();
    if (mounted && _paymentPage != null) _follow();
  }

  /// What was refused before no longer counts: the form or the invoice is another one.
  void _forgetRefusal() {
    final receipt = invoiceReceiptProvider(widget.id);
    if (ref.read(receipt).failure != null) ref.read(receipt.notifier).reset();
  }

  Future<void> _refresh() {
    _forgetRefusal();
    return refreshOrTell(context, _invoice.refresh);
  }

  Future<void> _send(InvoiceDetail detail) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final notices = NoticeHost.of(context);
    final upload = ref.read(fileUploadProvider(_slot));
    final payment = await ref
        .read(invoiceReceiptProvider(widget.id).notifier)
        .send(
          detail,
          fileId: upload is UploadDone ? upload.file.id : null,
          reference: _reference.text,
          methodId: _methodId,
        );
    if (!mounted) return;
    if (payment != null) {
      Haptics.success();
      notices.done('Receipt sent');
      // For another receipt, should this one be rejected. The slot of the file empties itself with its form.
      _reference.clear();
      return;
    }
    final refused = _refusalsOf(ref.read(invoiceReceiptProvider(widget.id)).failure);
    if (const ['gatewayId', 'fileId', 'reference'].where(refused.containsKey).firstOrNull case final first?) {
      setState(() => _boxes.leadTo(first));
    }
  }

  /// The sentences of a refused receipt by the box they belong to; null for the whole form.
  static Map<String?, String> _refusalsOf(Failure? failure) => {
    if (failure != null)
      for (final refusal in invoiceReceiptRefusals(failure)) refusal.field: refusal.text,
  };

  /// Whether the receipt was sent and the invoice on screen does not know it yet.
  static bool _justSent(InvoiceDetail detail, ActionState<InvoicePayment> receipt) => switch (receipt) {
    ActionDone(:final value) => detail.payments.every((payment) => payment.id != value.id),
    _ => false,
  };

  static _Stage _stageOf(InvoiceDetail detail, ActionState<InvoicePayment> receipt, PaymentMethod? method) =>
      switch (detail.invoice.status) {
        InvoiceStatus.paid => _Stage.paid,
        InvoiceStatus.voided => _Stage.voided,
        InvoiceStatus.unknown => _Stage.unknown,
        // Before the payment page: whoever has paid there must not be asked to pay again.
        InvoiceStatus.open when detail.isAwaitingReview || _justSent(detail, receipt) => _Stage.review,
        InvoiceStatus.open when detail.paymentUrl != null =>
          detail.paymentPage == null ? _Stage.unpayable : _Stage.online,
        // An online method whose page is gone takes no receipt either.
        InvoiceStatus.open => method?.kind == MethodKind.automatic ? _Stage.unpayable : _Stage.transfer,
      };

  @override
  Widget build(BuildContext context) {
    final provider = invoiceProvider(widget.id);
    ref.listen(appActiveProvider, (_, active) => _onActivity(active));
    final value = ref.watch(provider);
    final receipt = ref.watch(invoiceReceiptProvider(widget.id));
    final detail = value.value;
    final method = knownMethod(ref, detail?.invoice.gatewayId);
    final stage = detail == null ? null : _stageOf(detail, receipt, method);
    final refusals = _refusalsOf(receipt.failure);
    final reference = receipt.failure == null ? null : failureReference(receipt.failure!);
    final button = switch (stage) {
      _Stage.transfer => SendReceiptButton(slot: _slot, busy: receipt.isRunning, onSend: () => _send(detail!)),
      _Stage.online => OnlinePaymentButtons(page: detail!.paymentPage!, onOpened: _follow, onCheck: _check),
      _ => null,
    };
    return QuietToasts(
      only: NotificationCategory.billing,
      child: PaymentFrame(
        detail == null ? 'Invoice' : 'Invoice ${detail.invoice.number}',
        button: button,
        refusal: stage == _Stage.transfer ? Refusal(refusals[null], reference: reference) : null,
        onRefresh: _refresh,
        child: Loaded(
          value,
          waiting: const PaymentBones(label: 'Loading the invoice'),
          onRetry: () => ref.invalidate(provider),
          failure: (failure) => _Unread(failure, onRetry: () => ref.invalidate(provider)),
          builder: (detail) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InvoiceHead(detail, method: method, badge: _badgeOf(stage!), stage: stage.ring),
              const SizedBox(height: 12),
              // The form may be gone by the time its refusal is read: the invoice moved on. In review its receipt has arrived.
              if (stage != _Stage.transfer && stage != _Stage.review)
                Refusal(refusals[null], reference: reference, padding: const EdgeInsets.only(bottom: 12)),
              PaymentCards(
                state: stage,
                children: [
                  ..._cards(detail, stage, receipt, refusals),
                  if (invoiceFacts(context, ref, detail.invoice) case final facts when facts.isNotEmpty)
                    PaymentFacts(facts),
                  if (detail.payments.isNotEmpty) InvoicePayments(detail.payments),
                  if (detail.invoice.pdfFileId case final file?) InvoiceDocument(file),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static StateBadge _badgeOf(_Stage stage) => switch (stage) {
    _Stage.transfer ||
    _Stage.online ||
    _Stage.unpayable => const StateBadge('Unpaid', tone: Tone.warning, icon: LucideIcons.clock),
    _Stage.review => const StateBadge('In review', tone: Tone.accent, icon: LucideIcons.hourglass),
    _Stage.paid => const StateBadge('Paid', tone: Tone.success, icon: LucideIcons.circleCheck),
    _Stage.voided => const StateBadge('Void', icon: LucideIcons.ban),
    _Stage.unknown => const StateBadge('Unknown', icon: LucideIcons.circleQuestionMark),
  };

  List<Widget> _cards(
    InvoiceDetail detail,
    _Stage stage,
    ActionState<InvoicePayment> receipt,
    Map<String?, String> refusals,
  ) {
    final last = _justSent(detail, receipt) ? null : lastPaymentOf(detail);
    final refused = last?.status == PaymentStatus.rejected;
    // What was paid online has no receipt.
    final online = last != null && last.receiptFileId == null;
    return switch (stage) {
      _Stage.transfer => [
        if (refused)
          StateCard(
            icon: LucideIcons.circleX,
            tone: Tone.danger,
            title: online ? 'Your last payment was rejected' : 'Your receipt was rejected',
            text: online
                ? 'You can pay this invoice again.'
                : 'Check your transfer and its receipt, then send the receipt again.',
          ),
        InvoiceTransfer(
          detail: detail,
          method: knownMethod(ref, _methodId),
          boxes: _boxes,
          methodError: refusals['gatewayId'],
          onMethod: receipt.isRunning
              ? null
              : (method) {
                  _forgetRefusal();
                  setState(() => _methodId = method.id);
                },
        ),
        ReceiptStep(
          slot: _slot,
          reference: _reference,
          boxes: _boxes,
          fileError: refusals['fileId'],
          referenceError: refusals['reference'],
          enabled: !receipt.isRunning,
          onChanged: _forgetRefusal,
        ),
      ],
      _Stage.online => [
        if (refused && _watch == PaymentWatch.off)
          const StateCard(
            icon: LucideIcons.circleX,
            tone: Tone.danger,
            title: 'Your last payment was rejected',
            text: 'You can pay this invoice again.',
          ),
        OnlinePaymentCard(_watch, outcome: 'Your wallet is credited'),
      ],
      _Stage.unpayable => [
        StateCard(
          icon: LucideIcons.unlink,
          title: 'The payment page is not available any more',
          text: 'If you did not finish paying, contact support or add funds again.',
          action: LinkButton('Contact support', onTap: _support),
        ),
      ],
      _Stage.review => [
        if (online)
          const StateCard(
            icon: LucideIcons.hourglass,
            tone: Tone.accent,
            title: 'Payment received',
            text: 'Your wallet is credited as soon as the payment is confirmed.',
          )
        else
          const StateCard(
            icon: LucideIcons.hourglass,
            tone: Tone.accent,
            title: 'We are checking your receipt',
            text: 'Your wallet is credited as soon as the receipt is approved.',
          ),
      ],
      _Stage.paid => [
        StateCard(
          icon: LucideIcons.circleCheck,
          tone: Tone.success,
          title: 'This invoice is paid',
          text: switch (detail.invoice.paidAt) {
            final paid? => 'The payment arrived on ${formatDate(paid)}.',
            null => 'There is nothing left to do.',
          },
        ),
      ],
      // A rejected payment voids a top-up.
      _Stage.voided when refused => [
        StateCard(
          icon: LucideIcons.circleX,
          tone: Tone.danger,
          title: online ? 'Your payment was rejected' : 'Your receipt was rejected',
          text: 'Nothing was added to your wallet. If you sent the money, contact support.',
          action: LinkButton('Contact support', onTap: _support),
        ),
      ],
      _Stage.voided => const [
        StateCard(icon: LucideIcons.ban, title: 'This invoice was voided', text: 'No payment is needed.'),
      ],
      _Stage.unknown => [
        StateCard(
          icon: LucideIcons.circleQuestionMark,
          title: 'This app does not know the state of this invoice',
          text: 'Update the app, or ask support about it.',
          action: LinkButton('Contact support', onTap: _support),
        ),
      ],
    };
  }

  void _support() => Go.of(context).to(const AppDestination.newTicket());
}

/// The invoice could not be read, or the account has none with this number.
class _Unread extends StatelessWidget {
  const _Unread(this.failure, {required this.onRetry});

  final Object failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => switch (failure) {
    ApiFailure(status: 404) => StageMessage(
      icon: LucideIcons.searchX,
      title: 'We could not find this invoice',
      text: 'The link may belong to another account.',
      actions: [
        AppButton(
          'All invoices',
          kind: ButtonKind.stage,
          onTap: () => Go.of(context).to(const AppDestination.invoices(), replace: true),
        ),
      ],
    ),
    _ => FailureMessage(failure, onRetry: onRetry),
  };
}

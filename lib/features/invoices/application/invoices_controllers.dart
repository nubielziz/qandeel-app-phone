import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/idempotency/idempotency_keys.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/core/state/refreshable_notifier.dart';
import 'package:imei_hub/features/invoices/data/api_invoices_repository.dart';
import 'package:imei_hub/features/invoices/domain/invoice.dart';
import 'package:imei_hub/features/invoices/domain/invoice_filter.dart';
import 'package:imei_hub/features/invoices/domain/invoice_rules.dart';
import 'package:imei_hub/features/invoices/domain/invoices_repository.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/wallet/application/account_family_scope.dart';
import 'package:imei_hub/features/wallet/application/payment_page.dart';
import 'package:imei_hub/features/wallet/application/statement_controllers.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:imei_hub/features/wallet/domain/receipt.dart';
import 'package:meta/meta.dart';

final invoicesRepositoryProvider = Provider<InvoicesRepository>(
  (ref) => ApiInvoicesRepository(ref.watch(apiClientProvider)),
);

/// What the list of invoices is narrowed to and how it is ordered.
final class InvoiceFilterController extends Notifier<InvoiceFilter> {
  @override
  InvoiceFilter build() {
    ref.watch(accountScopeOrNullProvider);
    return const InvoiceFilter();
  }

  void choose(InvoiceFilter filter) => state = filter;
}

final invoiceFilterProvider = NotifierProvider.autoDispose<InvoiceFilterController, InvoiceFilter>(
  InvoiceFilterController.new,
);

/// The invoices that match [invoiceFilterProvider], a page at a time.
final class InvoicesController extends PagedNotifier<Invoice> {
  @override
  int get pageSize => 20;

  @override
  ReadPage<Invoice> source() {
    ref.watchFamily(AccountFamily.client);
    final repository = ref.watch(invoicesRepositoryProvider);
    final filter = ref.watch(invoiceFilterProvider);
    ref.refreshOnLive(moneyEvents, () => unawaited(refresh()));
    return (start, limit, cancellation) =>
        repository.invoices(start: start, limit: limit, filter: filter, cancellation: cancellation);
  }

  @override
  Object idOf(Invoice item) => item.id;
}

final invoicesProvider = NotifierProvider.autoDispose<InvoicesController, AsyncValue<PagedState<Invoice>>>(
  InvoicesController.new,
);

/// The numbers of open, paid and voided invoices, each the total of a list of one row. A count that fails keeps the number
/// it had; a read that gets none of the three over numbers on screen is a failed one.
final class InvoiceCountsController extends RefreshableNotifier<InvoiceCounts> {
  @override
  Read<InvoiceCounts> source() {
    ref.watchFamily(AccountFamily.client);
    final repository = ref.watch(invoicesRepositoryProvider);
    ref.refreshOnLive(moneyEvents, () => unawaited(refresh()));
    return (cancellation) async {
      Failure? failed;
      Future<int?> count(InvoiceStatus status) async {
        try {
          final page = await repository.invoices(
            start: 0,
            limit: 1,
            filter: InvoiceFilter(status: status),
            cancellation: cancellation,
          );
          return page.total;
        } on Failure catch (failure) {
          // Not thrown here: it would leave `wait` wrapped in another error.
          failed = failure;
          return null;
        }
      }

      final (open, paid, voided) = await (
        count(InvoiceStatus.open),
        count(InvoiceStatus.paid),
        count(InvoiceStatus.voided),
      ).wait;
      // A dropped read is shown nowhere, and `state` may be gone by now.
      final shown = cancellation.isCancelled ? null : state.value;
      if (shown != null && open == null && paid == null && voided == null) throw failed!;
      return InvoiceCounts(open: open ?? shown?.open, paid: paid ?? shown?.paid, voided: voided ?? shown?.voided);
    };
  }
}

final invoiceCountsProvider = NotifierProvider.autoDispose<InvoiceCountsController, AsyncValue<InvoiceCounts>>(
  InvoiceCountsController.new,
);

/// One invoice with its payments.
final class InvoiceController extends RefreshableNotifier<InvoiceDetail> {
  InvoiceController(this.id);

  final int id;

  @override
  Read<InvoiceDetail> source() {
    ref.watchFamily(AccountFamily.client);
    final repository = ref.watch(invoicesRepositoryProvider);
    ref.refreshOnLive(moneyEvents, () => unawaited(refresh()));
    return (cancellation) => repository.invoice(id, cancellation: cancellation);
  }
}

final invoiceProvider = NotifierProvider.autoDispose.family<InvoiceController, AsyncValue<InvoiceDetail>, int>(
  InvoiceController.new,
);

/// After an invoice changed: what is on screen of it, of the lists and of the money is read again.
void _refreshInvoiceViews(Ref ref, {required int id}) {
  if (ref.read(invoiceProvider(id).exists)) unawaited(ref.read(invoiceProvider(id).notifier).refresh());
  if (ref.read(invoicesProvider.exists)) unawaited(ref.read(invoicesProvider.notifier).refresh());
  if (ref.read(invoiceCountsProvider.exists)) unawaited(ref.read(invoiceCountsProvider.notifier).refresh());
  if (ref.read(walletProvider.exists)) unawaited(ref.read(walletProvider.notifier).refresh());
  if (ref.read(statementProvider.exists)) unawaited(ref.read(statementProvider.notifier).refresh());
}

/// Where a new invoice leads.
@immutable
sealed class InvoiceStart {
  const InvoiceStart(this.detail);

  final InvoiceDetail detail;
}

/// Shown itself: its transfer details and the receipt.
final class InvoiceCreated extends InvoiceStart {
  const InvoiceCreated(super.detail);
}

final class InvoicePaymentOpened extends InvoiceStart {
  const InvoicePaymentOpened(super.detail);
}

/// The invoice exists, but its payment page could not be opened.
final class InvoicePaymentNotOpened extends InvoiceStart {
  const InvoicePaymentNotOpened(super.detail);
}

/// The Add funds form of a merchant: it makes a top-up invoice. One instance lives as long as one opening of the form, so it
/// has its own key. `invoiceCreateRefusals` words its failures.
final class InvoiceFormController extends ActionNotifier<InvoiceStart> {
  late IdempotencyKeys _keys;

  @override
  ActionState<InvoiceStart> build() {
    ref.watch(accountScopeOrNullProvider);
    _keys = IdempotencyKeys();
    return super.build();
  }

  /// Creates an invoice for the typed [amount]. What the method is sure to refuse is not sent.
  Future<InvoiceStart?> send({required PaymentMethod? method, required String amount}) {
    final ref = this.ref;
    return perform(() async {
      ref.requireFamily(AccountFamily.client);
      final typed = Money.tryParseInput(amount, accountCurrency);
      final problem = method == null ? (typed == null ? 'amount_shape' : null) : invoiceAmountProblem(typed, method);
      if (typed == null || method == null || problem != null) {
        throw ValidationFailure([
          if (method == null) const FieldFailure(field: 'gatewayId', code: 'required'),
          if (problem != null) FieldFailure(field: 'amount', code: problem),
        ]);
      }
      final detail = await _keys.guard([
        typed.amount,
        method.id,
      ], (key) => ref.read(invoicesRepositoryProvider).create(amount: typed, methodId: method.id, idempotencyKey: key));
      // Signed out on the way: nothing is opened for whoever is here now.
      if (!ref.mounted) throw const CancelledFailure();
      _refreshInvoiceViews(ref, id: detail.invoice.id);
      if (detail.paymentUrl == null || detail.invoice.status != InvoiceStatus.open) return InvoiceCreated(detail);
      if (!await openPaymentPage(ref, detail.paymentPage)) return InvoicePaymentNotOpened(detail);
      return InvoicePaymentOpened(detail);
    });
  }
}

final invoiceFormProvider = NotifierProvider.autoDispose<InvoiceFormController, ActionState<InvoiceStart>>(
  InvoiceFormController.new,
);

/// The transfer receipt of an invoice. `invoiceReceiptRefusals` words its failures.
final class InvoiceReceiptController extends ActionNotifier<InvoicePayment> {
  InvoiceReceiptController(this.id);

  final int id;

  @override
  ActionState<InvoicePayment> build() {
    ref.watch(accountScopeOrNullProvider);
    return super.build();
  }

  /// [invoice] is the one on screen. [fileId] is the uploaded receipt, [reference] what is printed on the transfer (may be
  /// empty), and [methodId] the manual method used, only for an invoice that names none.
  Future<InvoicePayment?> send(InvoiceDetail invoice, {required int? fileId, String reference = '', int? methodId}) {
    final ref = this.ref;
    return perform(() async {
      ref.requireFamily(AccountFamily.client);
      final note = reference.trim();
      final needsMethod = invoice.receiptNeedsMethod;
      checkReceipt(
        fileId: fileId,
        reference: note,
        also: [if (needsMethod && methodId == null) const FieldFailure(field: 'gatewayId', code: 'required')],
      );
      try {
        final payment = await ref
            .read(invoicesRepositoryProvider)
            .sendReceipt(id, fileId: fileId!, reference: note, methodId: needsMethod ? methodId : null);
        if (!ref.mounted) throw const CancelledFailure();
        _refreshInvoiceViews(ref, id: id);
        return payment;
      } on ApiFailure catch (failure) {
        // The invoice moved on: what is on screen is old.
        if (ref.mounted && failure.code == ApiCodes.conflict) _refreshInvoiceViews(ref, id: id);
        rethrow;
      }
    });
  }
}

final invoiceReceiptProvider = NotifierProvider.autoDispose
    .family<InvoiceReceiptController, ActionState<InvoicePayment>, int>(InvoiceReceiptController.new);

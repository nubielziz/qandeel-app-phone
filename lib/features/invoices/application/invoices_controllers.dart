import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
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
import 'package:imei_hub/features/session/application/account_action.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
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
    ref.refreshOnLive(moneyEvents, () => unawaited(reread()));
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

/// One invoice with its payments. While a receipt of it is checked, it reads itself again: the API sends no live event for a
/// receipt that is rejected, which voids a top-up. The lists and the wallet hear when it is no longer open.
final class InvoiceController extends RefreshableNotifier<InvoiceDetail> {
  InvoiceController(this.id);

  static const _period = Duration(seconds: 30);

  final int id;

  @override
  Read<InvoiceDetail> source() {
    final ref = this.ref..watchFamily(AccountFamily.client);
    final repository = ref.watch(invoicesRepositoryProvider);
    ref.refreshOnLive(moneyEvents, () => unawaited(refresh()));
    final period = Timer.periodic(_period, (_) {
      if (ref.read(appActiveProvider) && (state.value?.isAwaitingReview ?? false)) unawaited(refresh());
    });
    ref.onDispose(period.cancel);
    listenSelf((before, now) {
      final status = now.value?.invoice.status;
      final wasOpen = before?.value?.invoice.status == InvoiceStatus.open;
      if (wasOpen && status != null && status != InvoiceStatus.open) ref.read(_invoiceViewsProvider).refresh();
    });
    return (cancellation) => repository.invoice(id, cancellation: cancellation);
  }
}

final invoiceProvider = NotifierProvider.autoDispose.family<InvoiceController, AsyncValue<InvoiceDetail>, int>(
  InvoiceController.new,
);

/// What shows the invoices and the money of a merchant. An action takes it before its request, so that it also works when the
/// form is closed by the time the answer is there.
final class _InvoiceViews {
  _InvoiceViews(this._ref);

  final Ref _ref;

  /// Reads the invoice with this id, the lists, the counts, the wallet and its statement again, as far as they are on
  /// screen.
  void refresh([int? invoice]) {
    if (invoice != null && _ref.read(invoiceProvider(invoice).exists)) {
      unawaited(_ref.read(invoiceProvider(invoice).notifier).refresh());
    }
    if (_ref.read(invoicesProvider.exists)) unawaited(_ref.read(invoicesProvider.notifier).reread());
    if (_ref.read(invoiceCountsProvider.exists)) unawaited(_ref.read(invoiceCountsProvider.notifier).refresh());
    if (_ref.read(walletProvider.exists)) unawaited(_ref.read(walletProvider.notifier).refresh());
    if (_ref.read(statementProvider.exists)) unawaited(_ref.read(statementProvider.notifier).reread());
  }
}

final _invoiceViewsProvider = Provider<_InvoiceViews>(_InvoiceViews.new);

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

/// The Add funds form of a merchant: it makes a top-up invoice. An invoice whose answer was lost is never made twice, also from
/// another opening of the form. `invoiceCreateRefusals` words its failures.
final class InvoiceFormController extends AccountActionNotifier<InvoiceStart> {
  /// Creates an invoice for the typed [amount]. What the method is sure to refuse is not sent.
  Future<InvoiceStart?> send({required PaymentMethod? method, required String amount}) => perform(() async {
    final ref = this.ref;
    final scope = ref.requireFamily(AccountFamily.client);
    final typed = Money.tryParseInput(amount, accountCurrency);
    final problem = method == null ? (typed == null ? 'amount_shape' : null) : invoiceAmountProblem(typed, method);
    if (typed == null || method == null || problem != null) {
      throw ValidationFailure([
        if (method == null) const FieldFailure(field: 'gatewayId', code: 'required'),
        if (problem != null) FieldFailure(field: 'amount', code: problem),
      ]);
    }
    final views = ref.read(_invoiceViewsProvider);
    final repository = ref.read(invoicesRepositoryProvider);
    final now = ref.read(clockProvider);
    final InvoiceDetail detail;
    try {
      detail = await ref.read(keptKeysProvider).guard('invoice.${scope.accountId}', (key) {
        // The form was closed or the account changed while the key was looked up.
        if (isOver(ref)) throw const CancelledFailure();
        return repository.create(amount: typed, methodId: method.id, idempotencyKey: key);
      }, isSpent: (detail) => !detail.isPayable(now()));
    } on Failure catch (failure) {
      // The invoice may exist all the same, or an earlier one does.
      if (failure.isOutcomeUnknown || failure.code == ApiCodes.idempotencyKeyReused) views.refresh();
      rethrow;
    }
    views.refresh(detail.invoice.id);
    // The form was closed or the account signed out on the way: nothing is opened for whoever is here now.
    if (isOver(ref)) throw const CancelledFailure();
    if (detail.paymentUrl == null || detail.invoice.status != InvoiceStatus.open) return InvoiceCreated(detail);
    final page = detail.paymentPage;
    if (page == null || !await ref.read(externalLauncherProvider).openInBrowserTab(page)) {
      return InvoicePaymentNotOpened(detail);
    }
    return InvoicePaymentOpened(detail);
  });
}

final invoiceFormProvider = NotifierProvider.autoDispose<InvoiceFormController, ActionState<InvoiceStart>>(
  InvoiceFormController.new,
);

/// The transfer receipt of an invoice. `invoiceReceiptRefusals` words its failures.
final class InvoiceReceiptController extends AccountActionNotifier<InvoicePayment> {
  InvoiceReceiptController(this.id);

  final int id;

  /// [invoice] is the one on screen. [fileId] is the uploaded receipt, [reference] what is printed on the transfer (may be
  /// empty), and [methodId] the manual method used, only for an invoice that names none.
  Future<InvoicePayment?> send(InvoiceDetail invoice, {required int? fileId, String reference = '', int? methodId}) =>
      perform(() async {
        final ref = this.ref;
        ref.requireFamily(AccountFamily.client);
        final note = latinDigits(reference.trim());
        final needsMethod = invoice.receiptNeedsMethod;
        checkReceipt(
          fileId: fileId,
          reference: note,
          also: [if (needsMethod && methodId == null) const FieldFailure(field: 'gatewayId', code: 'required')],
        );
        final views = ref.read(_invoiceViewsProvider);
        try {
          final payment = await ref
              .read(invoicesRepositoryProvider)
              .sendReceipt(id, fileId: fileId!, reference: note, methodId: needsMethod ? methodId : null);
          views.refresh(id);
          return payment;
        } on Failure catch (failure) {
          // Nobody knows whether the receipt arrived: the invoice itself says so.
          if (failure.isOutcomeUnknown && ref.read(invoiceProvider(id).exists)) {
            final reading = ref.read(invoiceProvider(id).notifier).refresh();
            views.refresh();
            final unread = await reading;
            if (isOver(ref)) throw const CancelledFailure();
            final known = {for (final payment in invoice.payments) payment.id};
            final payments = unread == null ? ref.read(invoiceProvider(id)).value?.payments : null;
            final arrived = payments?.where((payment) => !known.contains(payment.id)).firstOrNull;
            if (arrived != null) return arrived;
          } else if (failure.isOutcomeUnknown || failure.code == ApiCodes.conflict) {
            // The invoice may have moved on: what is on screen is old.
            views.refresh(id);
          }
          rethrow;
        }
      });
}

final invoiceReceiptProvider = NotifierProvider.autoDispose
    .family<InvoiceReceiptController, ActionState<InvoicePayment>, int>(InvoiceReceiptController.new);

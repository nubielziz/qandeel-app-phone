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
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/wallet/application/account_family_scope.dart';
import 'package:imei_hub/features/wallet/application/payment_page.dart';
import 'package:imei_hub/features/wallet/application/return_check_controller.dart';
import 'package:imei_hub/features/wallet/application/statement_controllers.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/data/api_top_up_repository.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:imei_hub/features/wallet/domain/receipt.dart';
import 'package:imei_hub/features/wallet/domain/top_up.dart';
import 'package:imei_hub/features/wallet/domain/top_up_amount.dart';
import 'package:imei_hub/features/wallet/domain/top_up_refusal.dart';
import 'package:imei_hub/features/wallet/domain/top_up_repository.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';
import 'package:meta/meta.dart';

final topUpRepositoryProvider = Provider<TopUpRepository>((ref) => ApiTopUpRepository(ref.watch(apiClientProvider)));

/// Reads the wallet, its statement and the lists of top-ups again after money moved or a top-up changed. What nobody watches
/// is left alone: it reads when it is opened.
void refreshWalletViews(Ref ref) {
  if (ref.read(walletProvider.exists)) unawaited(ref.read(walletProvider.notifier).refresh());
  if (ref.read(statementProvider.exists)) unawaited(ref.read(statementProvider.notifier).refresh());
  if (ref.read(latestTopUpsProvider.exists)) unawaited(ref.read(latestTopUpsProvider.notifier).refresh());
  if (ref.read(topUpsProvider.exists)) unawaited(ref.read(topUpsProvider.notifier).refresh());
}

/// The ten newest top-ups, for the wallet itself.
final class LatestTopUpsController extends RefreshableNotifier<List<TopUp>> {
  @override
  Read<List<TopUp>> source() {
    ref.watchFamily(AccountFamily.store);
    final repository = ref.watch(topUpRepositoryProvider);
    ref.refreshOnLive(moneyEvents, () => unawaited(refresh()));
    return (cancellation) async => (await repository.topUps(start: 0, limit: 10, cancellation: cancellation)).items;
  }
}

final latestTopUpsProvider = NotifierProvider.autoDispose<LatestTopUpsController, AsyncValue<List<TopUp>>>(
  LatestTopUpsController.new,
);

/// Every top-up, a page at a time.
final class TopUpsController extends PagedNotifier<TopUp> {
  @override
  ReadPage<TopUp> source() {
    ref.watchFamily(AccountFamily.store);
    final repository = ref.watch(topUpRepositoryProvider);
    ref.refreshOnLive(moneyEvents, () => unawaited(refresh()));
    return (start, limit, cancellation) => repository.topUps(start: start, limit: limit, cancellation: cancellation);
  }

  @override
  Object idOf(TopUp item) => item.id;
}

final topUpsProvider = NotifierProvider.autoDispose<TopUpsController, AsyncValue<PagedState<TopUp>>>(
  TopUpsController.new,
);

/// One top-up with its instructions and its payment page.
final class TopUpController extends RefreshableNotifier<TopUp> {
  TopUpController(this.id);

  final int id;

  @override
  Read<TopUp> source() {
    ref.watchFamily(AccountFamily.store);
    final repository = ref.watch(topUpRepositoryProvider);
    ref.refreshOnLive(moneyEvents, () => unawaited(refresh()));
    return (cancellation) => repository.topUp(id, cancellation: cancellation);
  }

  /// Shows the answer of an action.
  void take(TopUp topUp) => show(topUp);
}

final topUpProvider = NotifierProvider.autoDispose.family<TopUpController, AsyncValue<TopUp>, int>(TopUpController.new);

/// Where a new top-up leads.
@immutable
sealed class TopUpStart {
  const TopUpStart(this.topUp);

  final TopUp topUp;
}

/// Shown itself: a manual one, with its instructions.
final class TopUpCreated extends TopUpStart {
  const TopUpCreated(super.topUp);
}

/// The payment page is open, and `returnCheckProvider` of this top-up follows the payment.
final class TopUpPaymentOpened extends TopUpStart {
  const TopUpPaymentOpened(super.topUp);
}

/// The top-up exists, but its payment page could not be opened.
final class TopUpPaymentNotOpened extends TopUpStart {
  const TopUpPaymentNotOpened(super.topUp);
}

/// The Add funds form of a retail account. One instance lives as long as one opening of the form, so it has its own key.
/// `topUpRefusals` words its failures.
final class TopUpFormController extends ActionNotifier<TopUpStart> {
  late IdempotencyKeys _keys;

  @override
  ActionState<TopUpStart> build() {
    ref.watch(accountScopeOrNullProvider);
    _keys = IdempotencyKeys();
    return super.build();
  }

  /// Creates a top-up of the typed [amount]. What the API is sure to refuse is not sent.
  Future<TopUpStart?> send({required RetailWallet wallet, required PaymentMethod? method, required String amount}) {
    final ref = this.ref;
    return perform(() async {
      ref.requireFamily(AccountFamily.store);
      final typed = Money.tryParseInput(amount, accountCurrency);
      final problem = topUpAmountProblem(typed, method: method, limits: wallet.limits);
      final refused = [
        if (method == null)
          const FieldFailure(field: 'gatewayId', code: 'required')
        else if (!method.isUsable(walletOnHold: wallet.frozenAt != null))
          const FieldFailure(field: 'gatewayId', code: 'unavailable'),
        if (problem != null) FieldFailure(field: 'amount', code: problem.code),
      ];
      if (typed == null || method == null || refused.isNotEmpty) throw ValidationFailure(refused);
      final TopUp topUp;
      try {
        topUp = await _keys.guard([
          typed.amount,
          method.id,
        ], (key) => ref.read(topUpRepositoryProvider).create(amount: typed, methodId: method.id, idempotencyKey: key));
      } on ApiFailure catch (failure) {
        // Such a refusal can mean that the wallet changed since it was read.
        if (ref.mounted && (failure.status == 409 || failure.status == 422)) refreshWalletViews(ref);
        rethrow;
      }
      // Signed out on the way: nothing is opened for whoever is here now.
      if (!ref.mounted) throw const CancelledFailure();
      refreshWalletViews(ref);
      return _open(ref, topUp);
    });
  }

  Future<TopUpStart> _open(Ref ref, TopUp topUp) async {
    if (topUp.method.kind != MethodKind.automatic || topUp.status != TopUpStatus.awaitingPayment) {
      return TopUpCreated(topUp);
    }
    if (!await openPaymentPage(ref, topUp.paymentPage)) return TopUpPaymentNotOpened(topUp);
    // The payment is followed from now on, whether or not a screen asks for it yet.
    if (ref.mounted) ref.listen(returnCheckProvider(topUp.id), (_, _) {});
    return TopUpPaymentOpened(topUp);
  }
}

final topUpFormProvider = NotifierProvider.autoDispose<TopUpFormController, ActionState<TopUpStart>>(
  TopUpFormController.new,
);

/// Sends one action of the top-up [id]: its answer replaces what is shown, and a top-up that moved on is read again.
Future<TopUp> _act(Ref ref, int id, Future<TopUp> Function() send) async {
  ref.requireFamily(AccountFamily.store);
  try {
    final topUp = await send();
    if (!ref.mounted) throw const CancelledFailure();
    if (ref.read(topUpProvider(id).exists)) ref.read(topUpProvider(id).notifier).take(topUp);
    refreshWalletViews(ref);
    return topUp;
  } on Failure catch (failure) {
    if (ref.mounted && hasMovedOn(failure)) {
      if (ref.read(topUpProvider(id).exists)) unawaited(ref.read(topUpProvider(id).notifier).refresh());
      refreshWalletViews(ref);
    }
    rethrow;
  }
}

/// The transfer receipt of a manual top-up. `topUpRefusals` words its failures.
final class TopUpReceiptController extends ActionNotifier<TopUp> {
  TopUpReceiptController(this.id);

  final int id;
  late IdempotencyKeys _keys;

  @override
  ActionState<TopUp> build() {
    ref.watch(accountScopeOrNullProvider);
    _keys = IdempotencyKeys();
    return super.build();
  }

  /// [fileId] is the uploaded receipt; [reference] is what is printed on the transfer, and may be empty.
  Future<TopUp?> send({required int? fileId, String reference = ''}) {
    final ref = this.ref;
    return perform(() {
      final note = reference.trim();
      checkReceipt(fileId: fileId, reference: note);
      return _act(
        ref,
        id,
        () => _keys.guard(
          [fileId, note],
          (key) =>
              ref.read(topUpRepositoryProvider).sendReceipt(id, fileId: fileId!, reference: note, idempotencyKey: key),
        ),
      );
    });
  }
}

final topUpReceiptProvider = NotifierProvider.autoDispose.family<TopUpReceiptController, ActionState<TopUp>, int>(
  TopUpReceiptController.new,
);

/// Cancels a manual top-up that waits for its money. `topUpRefusals` words its failures.
final class TopUpCancelController extends ActionNotifier<TopUp> {
  TopUpCancelController(this.id);

  final int id;
  late IdempotencyKeys _keys;

  @override
  ActionState<TopUp> build() {
    ref.watch(accountScopeOrNullProvider);
    _keys = IdempotencyKeys();
    return super.build();
  }

  Future<TopUp?> cancel() {
    final ref = this.ref;
    return perform(
      () => _act(
        ref,
        id,
        () => _keys.guard(null, (key) => ref.read(topUpRepositoryProvider).cancel(id, idempotencyKey: key)),
      ),
    );
  }
}

final topUpCancelProvider = NotifierProvider.autoDispose.family<TopUpCancelController, ActionState<TopUp>, int>(
  TopUpCancelController.new,
);

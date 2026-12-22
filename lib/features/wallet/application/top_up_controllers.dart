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
import 'package:imei_hub/features/session/application/account_action.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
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

/// What shows the money of a retail account. An action takes it before its request, so that it also works when the form is
/// closed by the time the answer is there.
final class WalletViews {
  WalletViews(this._ref);

  final Ref _ref;

  /// Reads the wallet, its statement, the lists of top-ups and the top-up with this id again. What nobody watches is left
  /// alone: it reads when it is opened.
  void refresh({int? topUp}) {
    if (_ref.read(walletProvider.exists)) unawaited(_ref.read(walletProvider.notifier).refresh());
    if (_ref.read(statementProvider.exists)) unawaited(_ref.read(statementProvider.notifier).reread());
    if (_ref.read(latestTopUpsProvider.exists)) unawaited(_ref.read(latestTopUpsProvider.notifier).refresh());
    if (_ref.read(topUpsProvider.exists)) unawaited(_ref.read(topUpsProvider.notifier).reread());
    if (topUp != null && _ref.read(topUpProvider(topUp).exists)) {
      unawaited(_ref.read(topUpProvider(topUp).notifier).refresh());
    }
  }
}

final walletViewsProvider = Provider<WalletViews>(WalletViews.new);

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
    ref.refreshOnLive(moneyEvents, () => unawaited(reread()));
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
final class TopUpFormController extends AccountActionNotifier<TopUpStart> {
  late IdempotencyKeys _keys;

  /// The top-up that may exist although its answer never came.
  ({Money amount, int methodId})? _unanswered;

  @override
  ActionState<TopUpStart> build() {
    _keys = IdempotencyKeys();
    _unanswered = null;
    return super.build();
  }

  /// Creates a top-up of the typed [amount]. What the API is sure to refuse is not sent, but a top-up whose answer was lost
  /// always goes again: it may count in the limits by now, and the API gives its answer once more.
  Future<TopUpStart?> send({required RetailWallet wallet, required PaymentMethod? method, required String amount}) =>
      perform(() async {
        final ref = this.ref;
        ref.requireFamily(AccountFamily.store);
        final typed = Money.tryParseInput(amount, accountCurrency);
        final again = _unanswered != null && _unanswered == (amount: typed, methodId: method?.id);
        final problem = topUpAmountProblem(typed, method: method, limits: wallet.limits);
        final refused = [
          if (method == null)
            const FieldFailure(field: 'gatewayId', code: 'required')
          else if (!method.isUsable(walletOnHold: wallet.frozenAt != null))
            const FieldFailure(field: 'gatewayId', code: 'unavailable'),
          if (problem != null) FieldFailure(field: 'amount', code: problem.code),
        ];
        if (typed == null || method == null || (refused.isNotEmpty && !again)) throw ValidationFailure(refused);
        final views = ref.read(walletViewsProvider);
        // Another top-up takes the key of the one before, which could then only be created a second time.
        if (!again) _unanswered = null;
        final TopUp topUp;
        try {
          topUp = await _keys.guard(
            [typed.amount, method.id],
            (key) => ref.read(topUpRepositoryProvider).create(amount: typed, methodId: method.id, idempotencyKey: key),
          );
        } on Failure catch (failure) {
          // The top-up may exist all the same, or the refusal means that the wallet changed since it was read.
          if (failure.isOutcomeUnknown || (failure is ApiFailure && (failure.status == 409 || failure.status == 422))) {
            views.refresh();
          }
          if (!isOver(ref)) {
            if (failure.isOutcomeUnknown) {
              _unanswered = (amount: typed, methodId: method.id);
            } else if (failure is ApiFailure && failure.isVerdict) {
              _unanswered = null;
            }
          }
          rethrow;
        }
        views.refresh();
        // The form was closed or the account signed out on the way: nothing is opened for whoever is here now.
        if (isOver(ref)) throw const CancelledFailure();
        _unanswered = null;
        return _open(ref, topUp);
      });

  Future<TopUpStart> _open(Ref ref, TopUp topUp) async {
    if (topUp.method.kind != MethodKind.automatic || topUp.status != TopUpStatus.awaitingPayment) {
      return TopUpCreated(topUp);
    }
    final page = topUp.paymentPage;
    if (page == null || !await ref.read(externalLauncherProvider).openInBrowserTab(page)) {
      return TopUpPaymentNotOpened(topUp);
    }
    // The payment is followed from now on, whether or not a screen asks for it yet.
    if (ref.mounted) ref.listen(returnCheckProvider(topUp.id), (_, _) {});
    return TopUpPaymentOpened(topUp);
  }
}

final topUpFormProvider = NotifierProvider.autoDispose<TopUpFormController, ActionState<TopUpStart>>(
  TopUpFormController.new,
);

/// One action on the top-up [id].
abstract class _TopUpActionController extends AccountActionNotifier<TopUp> {
  _TopUpActionController(this.id);

  final int id;
  late IdempotencyKeys _keys;

  @override
  ActionState<TopUp> build() {
    _keys = IdempotencyKeys();
    return super.build();
  }

  /// Sends the action; [body] is what it says, and the same one again uses the same key. The answer replaces what is shown,
  /// and a top-up that moved on is read again. When the answer is lost, the top-up says whether the action [isDone].
  Future<TopUp> _act(
    Object? body,
    Future<TopUp> Function(TopUpRepository repository, String key) send, {
    required bool Function(TopUp topUp) isDone,
  }) async {
    final ref = this.ref;
    ref.requireFamily(AccountFamily.store);
    final views = ref.read(walletViewsProvider);
    final repository = ref.read(topUpRepositoryProvider);
    try {
      final topUp = await _keys.guard(body, (key) => send(repository, key));
      if (isOver(ref)) {
        views.refresh(topUp: id);
        throw const CancelledFailure();
      }
      if (ref.read(topUpProvider(id).exists)) ref.read(topUpProvider(id).notifier).take(topUp);
      views.refresh();
      return topUp;
    } on Failure catch (failure) {
      if (failure.isOutcomeUnknown && ref.read(topUpProvider(id).exists)) {
        final reading = ref.read(topUpProvider(id).notifier).refresh();
        views.refresh();
        final unread = await reading;
        if (isOver(ref)) throw const CancelledFailure();
        final topUp = unread == null ? ref.read(topUpProvider(id)).value : null;
        if (topUp != null && isDone(topUp)) return topUp;
      } else if (failure.isOutcomeUnknown || hasMovedOn(failure)) {
        views.refresh(topUp: id);
      }
      rethrow;
    }
  }
}

/// The transfer receipt of a manual top-up. `topUpRefusals` words its failures.
final class TopUpReceiptController extends _TopUpActionController {
  TopUpReceiptController(super.id);

  /// [fileId] is the uploaded receipt; [reference] is what is printed on the transfer, and may be empty.
  Future<TopUp?> send({required int? fileId, String reference = ''}) => perform(() {
    final note = latinDigits(reference.trim());
    checkReceipt(fileId: fileId, reference: note);
    return _act(
      [fileId, note],
      (repository, key) => repository.sendReceipt(id, fileId: fileId!, reference: note, idempotencyKey: key),
      isDone: (topUp) => topUp.hasReceipt,
    );
  });
}

final topUpReceiptProvider = NotifierProvider.autoDispose.family<TopUpReceiptController, ActionState<TopUp>, int>(
  TopUpReceiptController.new,
);

/// Cancels a manual top-up that waits for its money. `topUpRefusals` words its failures.
final class TopUpCancelController extends _TopUpActionController {
  TopUpCancelController(super.id);

  Future<TopUp?> cancel() => perform(
    () => _act(
      null,
      (repository, key) => repository.cancel(id, idempotencyKey: key),
      isDone: (topUp) => topUp.status == TopUpStatus.cancelled,
    ),
  );
}

final topUpCancelProvider = NotifierProvider.autoDispose.family<TopUpCancelController, ActionState<TopUp>, int>(
  TopUpCancelController.new,
);

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/idempotency/idempotency_keys.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/state/build_life.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/domain/merchant_service.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/orders/application/order_form_state.dart';
import 'package:imei_hub/features/orders/application/orders_scope.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/orders/domain/order_draft.dart';
import 'package:imei_hub/features/orders/domain/order_refusal.dart';
import 'package:imei_hub/features/orders/domain/orders_repository.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';

/// Ordering one service as a merchant: the details, the review and the send. What was entered stays while the step
/// changes and while the service is read again.
final class OrderFormController extends Notifier<OrderFormState> with BuildLife<OrderFormState> {
  OrderFormController(this.serviceId);

  final int serviceId;

  /// The keys of this account's sends: a late answer of another account's send must not forget one of them.
  late IdempotencyKeys _keys;

  /// The last read of the service that started: only it may answer.
  late RequestCancellation _reading;

  /// The service is being read again, or could not be: what is on screen may not be what an order would be placed with,
  /// so nothing is sent.
  late bool _isOutdated;

  @override
  OrderFormState build() {
    final scope = ref.watch(accountScopeOrNullProvider);
    _keys = IdempotencyKeys();
    _isOutdated = false;
    _reading = RequestCancellation();
    ref.onDispose(() => _reading.cancel());
    if (scope == null || !scope.isMerchant) return const OrderFormUnavailable();
    ref.listen(walletProvider, (_, wallet) => _update((open) => open.copyWith(available: _spendable(wallet))));
    unawaited(_read());
    return const OrderFormLoading();
  }

  /// Reads the service again, with its price for this account. Returns why it failed, or null.
  Future<Failure?> reload() async {
    if (state is OrderFormUnavailable) return null;
    if (state is OrderFormFailed) state = const OrderFormLoading();
    return _readAgain();
  }

  void setQuantity(String typed) => _enter(quantityBox, (draft) => draft.copyWith(quantityText: typed));

  void setField(String key, String typed) =>
      _enter(inputBox(key), (draft) => draft.copyWith(values: {...draft.values, key: typed}));

  /// The uploaded file of a file service; null takes it away.
  void setFile(int? fileId) => _enter(fileBox, (draft) => draft.copyWith(fileId: fileId));

  /// Goes on to the review when the checks find nothing. Else the form stays, and this returns the first box with a
  /// message.
  String? proceed() {
    final open = _editable;
    if (open == null) return null;
    if (open.draft.problems.isNotEmpty) {
      final shown = open.copyWith(showsProblems: true);
      state = shown;
      return shown.draft.firstBox(shown.messages);
    }
    state = open.copyWith(
      step: OrderStep.review,
      showsProblems: true,
      refusedBoxes: const {},
      refusal: open.refusal is BoxesRefused ? null : open.refusal,
    );
    return null;
  }

  /// Back from the review.
  void editDetails() {
    if (_editable case final open?) state = open.copyWith(step: OrderStep.details);
  }

  /// Places the order. Does nothing while it is being sent, after it was placed or while the service is being read again.
  /// After a read that failed it only reads the service again.
  Future<void> place() async {
    final open = _editable;
    if (open == null) return;
    // The API guards the price it last listed, and a read lists the new one even when its answer is late or lost: the
    // price has to be on screen before an order is placed at it.
    if (_isOutdated) {
      if (!open.isReloading) await _readAgain();
      return;
    }
    if (open.draft.problems.isNotEmpty) {
      state = open.copyWith(step: OrderStep.details, showsProblems: true, refusedBoxes: const {}, refusal: null);
      return;
    }
    state = open.copyWith(isSending: true, refusedBoxes: const {}, refusal: null);

    final ref = this.ref;
    final keys = _keys;
    final repository = ref.read(ordersRepositoryProvider);
    final bus = ref.read(liveBusProvider);
    final body = open.draft.body;
    try {
      final order = await keys.guard(body, (key) => _send(ref, repository, body, key));
      bus.add(ordersChanged);
      if (!isOver(ref)) {
        _update((open) => open.copyWith(isSending: false, isWaiting: false, placedOrderId: order.id));
      }
    } on Failure catch (failure) {
      if (isOver(ref) || failure is CancelledFailure) return;
      await _refused(failure);
    }
  }

  /// Sends the order, and again with the same key while the first send of it still runs.
  Future<MerchantOrder> _send(Ref ref, OrdersRepository repository, Map<String, Object?> body, String key) async {
    for (var retry = 0; ; retry++) {
      try {
        return await repository.place(body, idempotencyKey: key);
      } on ApiFailure catch (failure) {
        if (failure.code != ApiCodes.idempotencyInProgress || retry >= maxInProgressRetries || isOver(ref)) rethrow;
        _update((open) => open.copyWith(isWaiting: true));
        await Future<void>.delayed(inProgressWait(failure.retryAfter));
        // The form was closed, or another account signed in.
        if (isOver(ref)) throw const CancelledFailure();
      }
    }
  }

  Future<void> _refused(Failure failure) async {
    final current = state;
    if (current is! OrderFormOpen) return;
    final (:boxes, :refusal) = readRefusal(failure, current.draft);
    state = current.copyWith(
      isSending: false,
      isWaiting: false,
      refusedBoxes: boxes,
      refusal: refusal,
      step: boxes.isEmpty ? current.step : OrderStep.details,
    );
    // After a moved price, and after a refused quantity, whose rule may have changed.
    if (failure.code == ApiCodes.priceChanged || boxes.containsKey(quantityBox)) await _readAgain();
  }

  /// The form, while what it holds may still change.
  OrderFormOpen? get _editable => switch (state) {
    final OrderFormOpen open when !open.isSending && open.placedOrderId == null => open,
    _ => null,
  };

  void _enter(String box, OrderDraft Function(OrderDraft draft) change) {
    if (_editable case final open?) {
      state = open.copyWith(draft: change(open.draft), refusedBoxes: {...open.refusedBoxes}..remove(box));
    }
  }

  void _update(OrderFormOpen Function(OrderFormOpen open) change) {
    if (state case final OrderFormOpen open) state = change(open);
  }

  /// [_read] for a form that may be on screen, which then says that the service is being read.
  Future<Failure?> _readAgain() {
    _isOutdated = true;
    _update((open) => open.copyWith(isReloading: true, reloadFailure: null));
    return _read();
  }

  Future<Failure?> _read() async {
    final ref = this.ref;
    _reading.cancel();
    final reading = _reading = RequestCancellation();
    try {
      final detail = await ref.read(catalogRepositoryProvider).merchantService(serviceId, cancellation: reading);
      if (isOver(ref) || reading.isCancelled) return null;
      _isOutdated = false;
      state = switch (state) {
        final OrderFormOpen open => _reread(open, detail),
        _ => OrderFormOpen(draft: OrderDraft.start(detail), available: _spendable(ref.read(walletProvider))),
      };
      return null;
    } on Failure catch (failure) {
      if (isOver(ref) || reading.isCancelled) return null;
      if (failure case ApiFailure(status: 404)) {
        state = const OrderFormUnavailable();
      } else if (state is OrderFormOpen) {
        _update((open) => open.copyWith(isReloading: false, reloadFailure: failure));
      } else {
        state = OrderFormFailed(failure);
      }
      return failure;
    }
  }

  /// A quantity that had to change is shown where it can be chosen.
  OrderFormOpen _reread(OrderFormOpen open, MerchantServiceDetail detail) {
    final draft = open.draft.reread(detail);
    final kept = draft.quantityText == open.draft.quantityText;
    return open.copyWith(draft: draft, step: kept ? open.step : OrderStep.details, isReloading: false);
  }

  Money? _spendable(AsyncValue<Wallet> wallet) => switch (wallet.value) {
    MerchantWallet(:final available) => available,
    _ => null,
  };
}

final orderFormProvider = NotifierProvider.autoDispose.family<OrderFormController, OrderFormState, int>(
  OrderFormController.new,
);

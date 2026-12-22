import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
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

  /// What the key of an unanswered order of this service is kept under.
  late String _kind;

  /// The key of every order sent from here, whatever is entered, until the API has placed one or says that the key was used: an
  /// order without an answer may have been placed, and with another key the next one would be placed as well.
  ({String value, bool isEarlier})? _key;

  /// The last read of the service that started: only it may answer.
  late RequestCancellation _reading;

  /// The entries of a send that may have arrived, as they were sent: sent again, they must be the same body, so that the
  /// API replays the first answer instead of placing a second order.
  OrderDraft? _unanswered;

  @override
  OrderFormState build() {
    final scope = ref.watch(accountScopeOrNullProvider);
    _key = null;
    _reading = RequestCancellation();
    _unanswered = null;
    ref.onDispose(() => _reading.cancel());
    if (scope == null || !scope.isMerchant) return const OrderFormUnavailable();
    _kind = 'order.${scope.accountId}.$serviceId';
    ref.listen(walletProvider, (_, wallet) => _update((open) => open.copyWith(available: _spendable(wallet))));
    ref.refreshOnLive({'price'}, () {
      if (_editable != null) unawaited(_readAgain());
    });
    unawaited(_read());
    return const OrderFormLoading();
  }

  /// Reads the service again, with its price for this account. Returns why it failed, or null. Does nothing while the
  /// order is being sent, which reads it itself.
  Future<Failure?> reload() async {
    if (state is OrderFormUnavailable) return null;
    if (state case OrderFormOpen(isSending: true)) return null;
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

  /// Reads the service again and places the order. Nothing is sent when that read fails, when what was entered no longer
  /// fits the service, or at a higher price than that of [shown], the order somebody agreed to, else of the one on screen. Does
  /// nothing while it is being sent or after it was placed. When the last order of this service got no answer and was placed,
  /// also from an earlier form, it places no second one and goes back to the details to say so.
  Future<void> place({OrderDraft? shown}) async {
    final open = _editable;
    if (open == null) return;
    if (open.draft.problems.isNotEmpty) {
      state = open.copyWith(step: OrderStep.details, showsProblems: true, refusedBoxes: const {}, refusal: null);
      return;
    }
    state = open.copyWith(
      isSending: true,
      isReloading: false,
      reloadFailure: null,
      refusedBoxes: const {},
      refusal: null,
    );

    final ref = this.ref;
    final kind = _kind;
    final kept = ref.read(keptKeysProvider);
    final repository = ref.read(ordersRepositoryProvider);
    final bus = ref.read(liveBusProvider);
    // The API guards only the price it last listed, and any other read of the app lists a new one: the price is compared
    // here, right before the order is sent.
    final failed = await _read();
    if (isOver(ref) || failed != null) return;
    final draft = _sendable(shown: shown ?? open.draft);
    if (draft == null) return;
    final sent = switch (_unanswered) {
      final last? when last.entersSame(draft) => last,
      _ => draft,
    };
    _unanswered = sent;
    var key = _key;
    if (key == null) {
      final earlier = await kept.read(kind);
      if (isOver(ref)) return;
      key = _key = (value: earlier ?? newIdempotencyKey(), isEarlier: earlier != null);
    }
    await kept.keep(kind, key.value);
    if (isOver(ref)) return;
    try {
      final (:order, :isReplay) = await _send(ref, repository, sent.body, key.value);
      bus.add(ordersChanged);
      unawaited(kept.forget(kind, key.value));
      if (isOver(ref)) return;
      _key = null;
      _unanswered = null;
      if (isReplay && key.isEarlier) {
        const failure = ApiFailure(status: 409, code: ApiCodes.idempotencyKeyReused);
        final refusal = EarlierOrderPlaced(failure, orderId: order.id);
        _update(
          (open) =>
              open.copyWith(isSending: false, isWaiting: false, refusal: refusal, doubt: null, step: OrderStep.details),
        );
      } else {
        _update((open) => open.copyWith(isSending: false, isWaiting: false, placedOrderId: order.id, doubt: null));
      }
    } on Failure catch (failure) {
      // The order may exist all the same, whether or not the form is still there to say so.
      if (failure.isOutcomeUnknown || failure is CancelledFailure) bus.add(ordersChanged);
      // Every other refusal places nothing and leaves the key as it was.
      final isUsed = failure.code == ApiCodes.idempotencyKeyReused;
      if (isUsed) unawaited(kept.forget(kind, key.value));
      if (isOver(ref) || failure is CancelledFailure) return;
      if (isUsed) _key = null;
      await _refused(failure);
    }
  }

  /// The form as just read, if it may be sent for what was [shown] at the tap. Else it says why and gives null.
  OrderDraft? _sendable({required OrderDraft shown}) {
    final current = state;
    if (current is! OrderFormOpen) return null;
    final draft = current.draft;
    if (draft.quantity != shown.quantity || draft.problems.isNotEmpty) {
      state = current.copyWith(isSending: false, step: OrderStep.details, showsProblems: true);
      return null;
    }
    // What was entered for a field the service has no more would be left out of the order without a word. An order whose
    // answer was lost is sent as it was.
    final asked = {for (final field in draft.detail.fields) field.key};
    final dropped = [
      for (final field in shown.detail.fields)
        if (!asked.contains(field.key) && field.sent(shown.values[field.key] ?? '') != null) field.label,
    ];
    if (dropped.isNotEmpty && !(_unanswered?.entersSame(draft) ?? false)) {
      state = current.copyWith(
        isSending: false,
        refusal: OrderFailed(
          const ApiFailure(status: 422, code: ApiCodes.validationFailed),
          'This service no longer asks for: ${dropped.join(', ')}. Check the order, then pay again.',
        ),
      );
      return null;
    }
    final listed = shown.detail.service.price;
    final price = draft.detail.service.price;
    if (price > listed) {
      const failure = ApiFailure(status: 409, code: ApiCodes.priceChanged);
      state = current.copyWith(
        isSending: false,
        refusal: PriceChanged(failure, listed: listed, current: price),
      );
      return null;
    }
    return draft;
  }

  /// Sends the order, and again with the same key while the first send of it still runs.
  Future<({MerchantOrder order, bool isReplay})> _send(
    Ref ref,
    OrdersRepository repository,
    Map<String, Object?> body,
    String key,
  ) async {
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
    // The session, the rank and the rate are judged before the key: such a refusal says nothing about an earlier send.
    final isSettled = failure is ApiFailure && failure.isVerdict && failure.status != 401 && failure.status != 403;
    if (isSettled) _unanswered = null;
    state = current.copyWith(
      isSending: false,
      isWaiting: false,
      refusedBoxes: boxes,
      refusal: refusal,
      doubt: failure.leavesDoubt || failure.code == ApiCodes.idempotencyInProgress
          ? failure
          : isSettled
          ? null
          : current.doubt,
      step: boxes.isEmpty && refusal is! EarlierOrderPlaced ? current.step : OrderStep.details,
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
      state = switch (state) {
        final OrderFormOpen open => _reread(open, detail),
        _ => OrderFormOpen(draft: OrderDraft.start(detail), available: _spendable(ref.read(walletProvider))),
      };
      return null;
    } on Failure catch (failure) {
      if (isOver(ref) || reading.isCancelled) return null;
      state = switch (state) {
        // What was entered stays, also when the service was switched off: it may come back.
        final OrderFormOpen open => open.copyWith(isSending: false, isReloading: false, reloadFailure: failure),
        _ when failure is ApiFailure && failure.status == 404 => const OrderFormUnavailable(),
        _ => OrderFormFailed(failure),
      };
      return failure;
    }
  }

  /// A quantity that had to change is shown where it can be chosen, and says why.
  OrderFormOpen _reread(OrderFormOpen open, MerchantServiceDetail detail) {
    final draft = open.draft.reread(detail);
    if (draft.quantity == open.draft.quantity) return open.copyWith(draft: draft, isReloading: false);
    return open.copyWith(
      draft: draft,
      step: OrderStep.details,
      refusedBoxes: {...open.refusedBoxes, quantityBox: draft.rule.invalidText},
      isReloading: false,
    );
  }

  Money? _spendable(AsyncValue<Wallet> wallet) => switch (wallet.value) {
    MerchantWallet(:final available) => available,
    _ => null,
  };
}

final orderFormProvider = NotifierProvider.autoDispose.family<OrderFormController, OrderFormState, int>(
  OrderFormController.new,
);

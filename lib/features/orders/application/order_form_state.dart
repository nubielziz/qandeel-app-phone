import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/orders/domain/order_draft.dart';
import 'package:imei_hub/features/orders/domain/order_refusal.dart';

part 'order_form_state.freezed.dart';

/// The two steps of ordering.
enum OrderStep { details, review }

/// What the order form of a merchant shows.
@immutable
sealed class OrderFormState {
  const OrderFormState();
}

final class OrderFormLoading extends OrderFormState {
  const OrderFormLoading();
}

/// The account cannot order this service: "not available for your account".
final class OrderFormUnavailable extends OrderFormState {
  const OrderFormUnavailable();
}

/// The service could not be read; reload the form.
final class OrderFormFailed extends OrderFormState {
  const OrderFormFailed(this.failure);

  final Failure failure;
}

/// The form of a service.
@freezed
abstract class OrderFormOpen with _$OrderFormOpen implements OrderFormState {
  const OrderFormOpen._();

  const factory OrderFormOpen({
    required OrderDraft draft,

    /// What the wallet can spend; null when it could not be read, and ordering stays possible.
    required Money? available,
    @Default(OrderStep.details) OrderStep step,

    /// The person asked to go on: from now on the checks of the app show their messages.
    @Default(false) bool showsProblems,

    /// The boxes the API refused, with its messages.
    @Default(<String, String>{}) Map<String, String> refusedBoxes,
    OrderRefusal? refusal,
    @Default(false) bool isSending,

    /// The first send of this order still runs at the API: it is sent again in a moment.
    @Default(false) bool isWaiting,

    /// The service is being read again.
    @Default(false) bool isReloading,

    /// Why the service could not be read again; what is shown may be out of date.
    Failure? reloadFailure,

    /// Why the last order sent from here got no answer, until one gets it: that order may have been placed.
    Failure? doubt,

    /// The order that was placed; the form is then done.
    int? placedOrderId,
  }) = _OrderFormOpen;

  /// The message under each box.
  Map<String, String> get messages => {
    if (showsProblems) ...draft.problems,
    ...refusedBoxes,
    // In the words of the rule as it stands now: it may have been read again since the refusal.
    if (refusedBoxes.containsKey(quantityBox)) quantityBox: draft.rule.invalidText,
  };

  /// What stays in the wallet after this order. Null also while nobody knows whether the wallet has paid it already.
  Money? get afterOrder => switch (available) {
    final money? when doubt == null => money - draft.total,
    _ => null,
  };

  /// The wallet does not cover the order. A notice, not a lock.
  bool get isLowBalance => switch (available) {
    final money? when doubt == null => draft.total > money,
    _ => false,
  };
}

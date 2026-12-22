import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/orders/domain/order_draft.dart';
import 'package:meta/meta.dart';

/// What the form says as a whole about an order that was not taken. [failure] has its code and its reference.
@immutable
sealed class OrderRefusal {
  const OrderRefusal(this.failure);

  final Failure failure;
}

/// The price is no longer the one that was shown.
final class PriceChanged extends OrderRefusal {
  const PriceChanged(super.failure, {required this.listed, required this.current});

  final Money listed;
  final Money current;
}

/// The same order is already open; [orderId] leads to it when the API names it.
final class DuplicateOrder extends OrderRefusal {
  const DuplicateOrder(super.failure, {required this.orderId});

  final int? orderId;
}

/// The wallet does not cover the order: money has to be added.
final class InsufficientFunds extends OrderRefusal {
  const InsufficientFunds(super.failure);
}

/// Only boxes were refused, and their messages say why.
final class BoxesRefused extends OrderRefusal {
  const BoxesRefused(super.failure);
}

final class OrderFailed extends OrderRefusal {
  const OrderFailed(super.failure, this.message);

  final String message;
}

/// Where a failed send shows: the refused boxes of [draft] with their messages, and the sentence for the whole form.
({Map<String, String> boxes, OrderRefusal refusal}) readRefusal(Failure failure, OrderDraft draft) {
  final boxes = <String, String>{};
  OrderRefusal? refusal;
  if (failure case ApiFailure(:final code, :final status, :final extensions, :final fields)) {
    switch (code) {
      case ApiCodes.priceChanged:
        final listed = _price(extensions['listedPrice']);
        final current = _price(extensions['currentPrice']);
        if (listed != null && current != null) refusal = PriceChanged(failure, listed: listed, current: current);
      case ApiCodes.duplicateOrder:
        final id = extensions['orderId'];
        refusal = DuplicateOrder(failure, orderId: id is int && id > 0 ? id : null);
      case ApiCodes.insufficientFunds:
        refusal = InsufficientFunds(failure);
    }
    if (refusal == null && status == 422 && fields.isNotEmpty) {
      final drawn = {
        quantityBox,
        for (final field in draft.detail.fields) inputBox(field.key),
        if (draft.takesFile) fileBox,
      };
      FieldFailure? elsewhere;
      for (final error in fields) {
        if (drawn.contains(error.field)) {
          boxes.putIfAbsent(error.field, () => fieldText(error));
        } else {
          elsewhere ??= error;
        }
      }
      // What no box can show is said for the whole form, so that it is never lost.
      refusal = elsewhere == null ? BoxesRefused(failure) : OrderFailed(failure, fieldText(elsewhere));
    }
  }
  return (boxes: boxes, refusal: refusal ?? OrderFailed(failure, failureText(failure)));
}

Money? _price(Object? amount) => amount is String ? Money.tryParse(amount, accountCurrency) : null;

/// How often the same order is sent again while the first send of it is still running.
const maxInProgressRetries = 3;

/// How long to wait before it is sent again: what the API asks, from one to ten seconds.
Duration inProgressWait(Duration? retryAfter) {
  final seconds = retryAfter == null ? 1 : (retryAfter.inMilliseconds / 1000).ceil();
  return Duration(seconds: seconds.clamp(1, 10));
}

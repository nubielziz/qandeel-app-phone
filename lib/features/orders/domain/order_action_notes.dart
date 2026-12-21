import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';

/// The sentence under Cancel and the one under Verify; null where there is nothing to say. An action the order offers is
/// never explained by a reason against it.
({String? cancel, String? verify}) orderActionNotes(MerchantOrder order) =>
    (cancel: _cancelNote(order), verify: _verifyNote(order));

String? _cancelNote(MerchantOrder order) {
  if (order.canCancel) {
    final until = order.cancelUntil;
    if (until == null) return null;
    return 'You can cancel until ${formatTime(until)}. After that the order is sent for processing.';
  }
  return switch (order.cancelBlocked) {
    CancelBlock.notAllowed => 'This service does not allow cancelling orders.',
    CancelBlock.alreadySent =>
      'This order was already sent for processing, so it can no longer be cancelled. '
          'Contact support if something is wrong.',
    CancelBlock.inProgress => 'Our team is already working on this order.',
    CancelBlock.closed || CancelBlock.unknown || null => null,
  };
}

String? _verifyNote(MerchantOrder order) {
  if (order.canVerify) {
    final until = order.verifyUntil;
    return until == null ? null : 'You can ask for verification until ${formatDateTime(until)}.';
  }
  return switch (order.verifyBlocked) {
    VerifyBlock.notCompleted => 'You can ask for verification once the order is completed.',
    VerifyBlock.windowPassed => 'The time to ask for verification has passed.',
    VerifyBlock.alreadyRequested || VerifyBlock.notAllowed || VerifyBlock.unknown || null => null,
  };
}

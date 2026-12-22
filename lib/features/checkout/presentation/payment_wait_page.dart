import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/features/checkout/application/checkout_form_state.dart';
import 'package:imei_hub/features/checkout/application/payment_wait_controller.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_form_page.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_page.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_parts.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_status.dart';
import 'package:material_ui/material_ui.dart';

/// Where the buyer lands after the payment page: it waits for the confirmation and then shows the order.
class PaymentWaitPage extends ConsumerStatefulWidget {
  const PaymentWaitPage(this.token, {super.key});

  /// Opens the checkout without an account, so it is a password: never shown.
  final String token;

  @override
  ConsumerState<PaymentWaitPage> createState() => _PaymentWaitPageState();
}

class _PaymentWaitPageState extends ConsumerState<PaymentWaitPage> with LeavesOnce {
  @override
  void initState() {
    super.initState();
    ref.listenManual(paymentWaitProvider(widget.token), (_, next) {
      if (next is! PaymentReceived) return;
      final order = placedOrder(next.checkout, null);
      if (order != null) leave(() => Go.of(context).placed(order));
    }, fireImmediately: true);
  }

  void _replaceWith(Widget page) =>
      unawaited(Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => page)));

  @override
  Widget build(BuildContext context) {
    final lost = ref.watch(paymentWaitProvider(widget.token).select((wait) => wait is WaitNotFound));
    if (lost) return const CheckoutMessagePage(title: 'Payment status', message: CheckoutNotFoundMessage());
    return PaymentStatusPage(
      widget.token,
      onChooseAgain: () => _replaceWith(CheckoutPage(widget.token, choosing: true)),
      onRestart: (CheckoutStart start) => _replaceWith(CheckoutFormPage(slug: start.slug, quantity: start.quantity)),
    );
  }
}

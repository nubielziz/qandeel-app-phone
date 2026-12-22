import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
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

  @override
  Widget build(BuildContext context) => PaymentStatusPage(
    widget.token,
    onChooseAgain: () => replaceWith(context, CheckoutPage(widget.token, returned: true)),
    onRestart: (start) => replaceWith(context, CheckoutFormPage(slug: start.slug, quantity: start.quantity)),
  );
}

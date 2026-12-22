import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/navigation/leaving.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/checkout/application/checkout_form_state.dart';
import 'package:imei_hub/features/checkout/application/open_checkout_controller.dart';
import 'package:imei_hub/features/checkout/application/open_checkout_state.dart';
import 'package:imei_hub/features/checkout/application/payment_wait_controller.dart';
import 'package:imei_hub/features/checkout/domain/checkout.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_form_page.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_parts.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_review.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_status.dart';
import 'package:material_ui/material_ui.dart';

/// The second step of a customer's purchase: an open checkout is looked over, agreed to and paid.
class CheckoutPage extends ConsumerStatefulWidget {
  const CheckoutPage(this.token, {super.key, this.art, this.returned = false, this.overForm = false});

  /// Opens the checkout without an account, so it is a password: never shown.
  final String token;

  /// The picture of the service, where the page before knew it: the checkout itself has none.
  final ServiceArt? art;

  /// Whether the buyer comes back from a payment page to choose another way to pay.
  final bool returned;

  /// Whether the form that opened the checkout lies under it. To start again, the page then closes with true: the form still holds
  /// what was typed.
  final bool overForm;

  @override
  ConsumerState<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends ConsumerState<CheckoutPage> with LeavesOnce {
  final _payButton = PayButtonPlace();

  /// A payment page was opened for this checkout, now or in an earlier run of the app: its money can still arrive.
  late bool _started = widget.returned;

  /// The buyer looks at where that payment stands, not at the ways to pay.
  bool _status = false;

  /// Stays on screen while the page of the placed order comes over it.
  OpenCheckoutState _shown = const CheckoutLoading();

  @override
  void initState() {
    super.initState();
    ref.listenManual(openCheckoutProvider(widget.token), _follow, fireImmediately: true);
  }

  void _follow(OpenCheckoutState? before, OpenCheckoutState next) {
    switch (next) {
      case CheckoutPaid(:final checkout):
        _toOrder(checkout);
      case CheckoutOpen(payment: PaymentIdle(), paymentStarted: true) when !_started:
        // Its money may be on the way: whoever paid there must not be asked to pay again.
        _started = _status = true;
      case CheckoutOpen(payment: PaymentPage(), :final problem):
        _started = true;
        // What a refused try leaves behind is the page of an earlier one.
        if (problem == null && before is CheckoutOpen && before.payment is PaymentSending) _status = true;
      default:
    }
  }

  void _toOrder(Checkout checkout) {
    final order = placedOrder(checkout, widget.art);
    if (order != null) leave(() => Go.of(context).placed(order, from: _payButton.take()));
  }

  void _show({required bool status}) => setState(() => _status = status);

  void _restart(CheckoutStart? start) =>
      widget.overForm ? Navigator.pop(context, true) : restartPurchase(context, start);

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(openCheckoutProvider(widget.token));
    if (!hasLeft) _shown = now;
    final state = _shown;
    final open = state is CheckoutOpen ? state : null;
    final waits = open == null ? state is CheckoutAwaitingPayment || state is CheckoutPaid : _started;
    if (waits) {
      // Also while the buyer looks at the ways to pay.
      ref.listen(paymentWaitProvider(widget.token), (_, next) {
        if (next case PaymentReceived(:final checkout)) _toOrder(checkout);
      });
    }
    final Widget page;
    if (waits && (open == null || _status)) {
      page = PaymentStatusPage(
        widget.token,
        key: const ValueKey('status'),
        art: widget.art,
        onChooseAgain: () => _show(status: false),
        onRestart: _restart,
      );
    } else if (_message(state) case final message?) {
      page = CheckoutMessagePage(key: const ValueKey('message'), title: 'Review and pay', message: message);
    } else {
      page = CheckoutReview(
        key: const ValueKey('review'),
        token: widget.token,
        state: open,
        art: widget.art,
        payButton: _payButton,
        onRestart: _restart,
        onSeeStatus: _started ? () => _show(status: true) : null,
      );
    }
    final paying = open != null && open.payment is PaymentSending && open.choice is BalanceChoice;
    return PopScope(
      // From the payment the way back leads to the ways to pay. Money that is on its way is waited for: it has an answer to give.
      canPop: !paying && (open == null || !_status),
      onPopInvokedWithResult: (left, _) {
        if (!left) _show(status: false);
      },
      child: PageSwap(child: page),
    );
  }

  /// Why there is nothing to pay, or null.
  Widget? _message(OpenCheckoutState state) => switch (state) {
    CheckoutLoading() || CheckoutOpen() || CheckoutPaid() || CheckoutAwaitingPayment() => null,
    CheckoutLoadFailed(:final failure) => FailureMessage(
      failure,
      onRetry: ref.read(openCheckoutProvider(widget.token).notifier).retry,
    ),
    CheckoutNotFound() => const CheckoutNotFoundMessage(),
    CheckoutForMerchant(:final checkout) => MerchantMessage(
      onOrder: () => Go.of(context).orderAgain(checkout.service.id, quantity: checkout.quantity, replace: true),
    ),
    CheckoutExpired(:final restart) => StageMessage(
      icon: LucideIcons.timer,
      title: 'This checkout has expired',
      text: "The price lock ended. Start again to get today's price.",
      actions: [
        AppButton(
          restart == null && !widget.overForm ? 'Browse services' : 'Start again',
          kind: ButtonKind.stage,
          onTap: () => _restart(restart),
        ),
      ],
    ),
  };
}

/// Starts the same purchase again in place of the page of [context]. Without its service the way back is the catalog.
void restartPurchase(BuildContext context, CheckoutStart? start) => start == null
    ? Go.of(context).to(const AppDestination.services(), replace: true)
    : replaceWith(context, CheckoutFormPage(slug: start.slug, quantity: start.quantity));

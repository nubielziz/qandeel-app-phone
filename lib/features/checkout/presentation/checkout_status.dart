import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/order_words.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/calm.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/steps.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/checkout/application/checkout_form_state.dart';
import 'package:imei_hub/features/checkout/application/open_checkout_controller.dart';
import 'package:imei_hub/features/checkout/application/open_checkout_state.dart';
import 'package:imei_hub/features/checkout/application/payment_wait_controller.dart';
import 'package:imei_hub/features/checkout/domain/checkout.dart';
import 'package:imei_hub/features/checkout/domain/payment_wait.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_parts.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

/// What the checkout of a state is about, or null while it is not known.
Checkout? checkoutOf(OpenCheckoutState state) => switch (state) {
  CheckoutOpen(:final checkout) ||
  CheckoutPaid(:final checkout) ||
  CheckoutExpired(:final checkout) ||
  CheckoutAwaitingPayment(:final checkout) ||
  CheckoutForMerchant(:final checkout) => checkout,
  CheckoutLoading() || CheckoutLoadFailed() || CheckoutNotFound() => null,
};

/// The picture of the service of [checkout]: the one the page before knew, else what its name says.
ServiceArt checkoutArt(ServiceArt? known, Checkout? checkout) =>
    known ?? ServiceArt(type: checkout?.service.type ?? ServiceType.unknown, title: checkout?.service.name);

/// The order of a checkout that was paid, or null while it is being made.
PlacedOrder? placedOrder(Checkout checkout, ServiceArt? art) => switch (checkout.trackingToken) {
  null => null,
  final token => PlacedOrder.customer(
    token,
    service: checkout.service.name,
    type: checkout.service.type,
    art: checkoutArt(art, checkout),
  ),
};

/// Where a payment stands, on a dark page: it is awaited, late, or here and its order is being made.
class PaymentStatusPage extends ConsumerStatefulWidget {
  const PaymentStatusPage(this.token, {required this.onChooseAgain, required this.onRestart, super.key, this.art});

  final String token;
  final ServiceArt? art;

  /// Leads back to the ways to pay.
  final VoidCallback onChooseAgain;

  /// Starts the same purchase again, or leads to other services with null: its service is not on sale any more.
  final ValueChanged<CheckoutStart?> onRestart;

  @override
  ConsumerState<PaymentStatusPage> createState() => _PaymentStatusPageState();
}

class _PaymentStatusPageState extends ConsumerState<PaymentStatusPage> {
  static const _ring = 300.0;
  static const _smallRing = 214.0;

  /// The empty edge of the ring lies under the bar and the words.
  static const _shown = 0.813;

  late final _open = openCheckoutProvider(widget.token);
  late final _wait = paymentWaitProvider(widget.token);
  Timer? _again;

  @override
  void initState() {
    super.initState();
    ref
      ..listenManual(_open, (_, open) {
        _again?.cancel();
        if (open is CheckoutLoadFailed) _again = Timer(waitAfterFailure, _readAgain);
      }, fireImmediately: true)
      ..listenManual(_wait, (_, _) => _readAgain())
      ..listenManual(appActiveProvider, (_, _) => _readAgain());
  }

  /// The wait asks again by itself after a failure, the checkout does not: it is read again while the wait gets its answers.
  void _readAgain() {
    final wait = ref.read(_wait);
    final answers = wait is WaitingForPayment && wait.failure == null && ref.read(appActiveProvider);
    if (answers && ref.read(_open) is CheckoutLoadFailed) ref.read(_open.notifier).retry();
  }

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final art = widget.art;
    final open = ref.watch(_open);
    final wait = ref.watch(_wait);
    if (wait is WaitNotFound) {
      return const CheckoutMessagePage(title: 'Payment status', message: CheckoutNotFoundMessage());
    }
    final colors = context.colors;
    final checkout = wait is PaymentReceived ? wait.checkout : checkoutOf(open);
    final paid = wait is PaymentReceived || open is CheckoutPaid;
    // A phone with little room gives its place to the words.
    final ring = MediaQuery.sizeOf(context).height < 700 ? _smallRing : _ring;
    final picture = checkoutArt(art, checkout);
    final top = MediaQuery.paddingOf(context).top;
    return AppPage(
      color: colors.stage,
      overDark: true,
      child: Stage(
        glowHeight: 250,
        edge: false,
        ringLight: RingLight(
          centre: Offset(MediaQuery.sizeOf(context).width / 2, top + 56 + ring * (0.5 - 0.073)),
          radius: ring * 2 / 3,
          strength: 0.12,
        ),
        child: Column(
          children: [
            const TopBar('Payment status', color: AppColors.onStage),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: AppPage.side),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          children: [
                            ExcludeSemantics(
                              child: SizedBox(
                                height: ring * _shown,
                                child: OverflowBox(
                                  maxHeight: ring,
                                  alignment: const Alignment(0, -0.21),
                                  child: OrderOrbit(
                                    size: ring,
                                    stage: paid ? OrbitStage.processing : OrbitStage.paid,
                                    fills: picture.fills,
                                    child: picture.picture(width: ring * 0.39),
                                  ),
                                ),
                              ),
                            ),
                            _Words(open: open, wait: wait, checkout: checkout, paid: paid),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 26, 12, 0),
                              child: StepList(_steps(checkout, paid: paid), onStage: true),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: NoticeFloor(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              AppPage.side,
                              28,
                              AppPage.side,
                              10 + MediaQuery.viewPaddingOf(context).bottom,
                            ),
                            child: Calm(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: _actions(open, wait, paid: paid),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<OrderStep> _steps(Checkout? checkout, {required bool paid}) {
    final time = checkout?.service.deliveryTime.trim() ?? '';
    return [
      const OrderStep('Service chosen', state: StepPhase.done),
      paid
          ? const OrderStep('Payment confirmed', state: StepPhase.done)
          : const OrderStep('Confirming the payment', state: StepPhase.now, end: 'Now'),
      paid
          ? const OrderStep('Creating your order', state: StepPhase.now, end: 'Now')
          : const OrderStep('Processing your order', state: StepPhase.next),
      OrderStep(
        'Delivered',
        state: StepPhase.next,
        end: time.isEmpty
            ? null
            : deliveredWithin(time) == null
            ? time
            : 'within $time',
      ),
    ];
  }

  /// At most one bright button, then the quieter ways.
  List<Widget> _actions(OpenCheckoutState open, PaymentWaitState wait, {required bool paid}) {
    final page = paymentPageOf(open);
    final late = wait is WaitTimedOut;
    final bright = [
      if (late)
        AppButton(
          'Check again',
          icon: LucideIcons.refreshCw,
          kind: ButtonKind.stage,
          onTap: ref.read(_wait.notifier).checkAgain,
        ),
      if (page != null && !paid)
        AppButton(
          page.opened ? 'Open the payment page again' : 'Open the payment page',
          icon: LucideIcons.externalLink,
          kind: late ? ButtonKind.stageQuiet : ButtonKind.stage,
          onTap: ref.read(_open.notifier).openPaymentPage,
        ),
      if (open is CheckoutOpen && !paid)
        AppButton(
          'Back to payment',
          kind: late || page != null ? ButtonKind.stageQuiet : ButtonKind.stage,
          onTap: widget.onChooseAgain,
        ),
      // Earlier it would invite a second payment.
      if (open case CheckoutAwaitingPayment(:final restart) || CheckoutExpired(:final restart) when late)
        AppButton(
          restart == null ? 'Browse services' : 'Start again',
          kind: ButtonKind.stageQuiet,
          onTap: () => widget.onRestart(restart),
        ),
    ];
    return [
      for (final (index, button) in bright.indexed) ...[if (index > 0) const SizedBox(height: 10), button],
      const SizedBox(height: 4),
      AppButton(
        'Contact support',
        kind: ButtonKind.text,
        color: AppColors.onStage,
        onTap: () => Go.of(context).to(const AppDestination.support()),
      ),
    ];
  }
}

/// The page of the payment that waits, or null.
PaymentPage? paymentPageOf(OpenCheckoutState state) => switch (state) {
  CheckoutOpen(payment: final PaymentPage page) => page,
  CheckoutAwaitingPayment(:final payment) => payment,
  _ => null,
};

class _Words extends ConsumerWidget {
  const _Words({required this.open, required this.wait, required this.checkout, required this.paid});

  final OpenCheckoutState open;
  final PaymentWaitState wait;
  final Checkout? checkout;
  final bool paid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final page = paymentPageOf(open);
    final reference = switch (wait) {
      WaitTimedOut(:final reference) => reference,
      _ => null,
    };
    final (title, text) = switch (wait) {
      WaitTimedOut() when paid => (
        'Payment received',
        'Your order takes longer than usual to appear. It will not be lost. Check again, or contact support and quote the '
            'reference below.',
      ),
      _ when paid => ('Payment received', 'We are creating your order…'),
      WaitTimedOut() => (
        'We have not received the payment confirmation yet',
        'If you paid, confirmation can take a few more minutes and your order will not be lost. Check again, or contact '
            'support and quote the reference below.',
      ),
      _ when page != null && !page.opened => (
        'The payment page did not open',
        'Nothing has been charged yet. Open it to go on with the payment.',
      ),
      _ => ('Confirming your payment', 'This usually takes a few seconds. If you paid, your order will not be lost.'),
    };
    final soft = AppType.body.copyWith(color: colors.stageInkSoft);
    return Column(
      children: [
        if (checkout case final checkout?)
          Text(
            '${_paidWith(checkout, page) ?? checkout.service.name}, ${moneyText(ref, checkout.display.gross)}',
            textAlign: TextAlign.center,
            style: AppType.bodyStrong.copyWith(color: AppColors.gold),
          ),
        const SizedBox(height: 4),
        Semantics(
          container: true,
          liveRegion: true,
          child: AnimatedSwitcher(
            duration: context.motion(Motion.change),
            // The next words fade in; the ones that leave are no longer read out.
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: [
                for (final words in previous) ExcludeSemantics(child: words),
                ?current,
              ],
            ),
            child: Column(
              key: ValueKey(title),
              children: [
                Heading(
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: AppType.stageTitle,
                    // Any larger, the longest word breaks on a small phone.
                    textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.7),
                  ),
                  apart: false,
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: MediaQuery.textScalerOf(context).scale(290)),
                  child: Text(text, textAlign: TextAlign.center, style: soft),
                ),
                if (reference != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Checkout reference: $reference',
                    textAlign: TextAlign.center,
                    style: AppType.smallStrong.copyWith(color: AppColors.onStage),
                  ),
                ],
                if (wait case WaitingForPayment(:final note?)) ...[
                  const SizedBox(height: 10),
                  Text(
                    note,
                    textAlign: TextAlign.center,
                    style: AppType.smallStrong.copyWith(color: AppColors.gold),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// The name of the way to pay, once its page was opened here. Before that it is only the one the shop proposes.
  String? _paidWith(Checkout checkout, PaymentPage? page) => switch (open) {
    CheckoutOpen(choice: GatewayChoice(:final code)) when page != null =>
      checkout.paymentMethods.where((method) => method.code == code).firstOrNull?.name,
    _ => null,
  };
}

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/order_words.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/common/quiet_toasts.dart';
import 'package:imei_hub/app/ui/common/times.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/calm.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/orbit/pay_handover.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/steps.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/checkout/presentation/purchase_parts.dart';
import 'package:imei_hub/features/notifications/domain/notification_item.dart';
import 'package:imei_hub/features/orders/application/merchant_order_controllers.dart';
import 'package:imei_hub/features/orders/application/tracked_order_controllers.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/orders/domain/tracked_order.dart';

/// Says that an order was placed, and follows it while the page is open. The Pay button at [from] turns into its ring.
class PlacedPage extends StatelessWidget {
  const PlacedPage(this.order, {super.key, this.from});

  final PlacedOrder order;
  final Rect? from;

  @override
  Widget build(BuildContext context) => QuietToasts(
    only: NotificationCategory.order,
    child: PayHandover(
      from: from,
      builder: (context, ringKey, {required landed}) =>
          _Placed(order, ringKey: ringKey, handedOver: from != null, landed: landed),
    ),
  );
}

/// What the page tells of an order, for both families.
@immutable
final class _Progress {
  const _Progress({
    this.status = OrderStatus.pending,
    this.delivery = '',
    this.chosen,
    this.paid,
    this.ended,
    this.started = false,
    this.refunded = false,
  });

  factory _Progress.ofMerchant(MerchantOrderDetail detail) {
    final MerchantOrderDetail(:order, :events) = detail;
    DateTime? last(OrderEventType type) => events.where((event) => event.type == type).lastOrNull?.createdAt;
    return _Progress(
      status: order.status,
      chosen: order.createdAt,
      // The amount is held in the moment the order is made.
      paid: last(OrderEventType.hold) ?? order.createdAt,
      ended: order.completedAt ?? last(OrderEventType.rejected),
      started: last(OrderEventType.accepted) != null,
      refunded: (last(OrderEventType.release) ?? last(OrderEventType.refund)) != null,
    );
  }

  factory _Progress.ofCustomer(TrackedOrder order) {
    DateTime? last(TimelineType type) => order.timeline.where((entry) => entry.type == type).lastOrNull?.createdAt;
    return _Progress(
      status: order.status,
      delivery: order.deliveryTime,
      chosen: order.placedAt,
      paid: last(TimelineType.paid),
      ended: order.completedAt ?? last(TimelineType.rejected),
      started: last(TimelineType.accepted) != null,
      refunded: last(TimelineType.refund) != null,
    );
  }

  final OrderStatus status;

  /// How long the delivery takes, in the words of the shop. The API says it for a customer's order only.
  final String delivery;
  final DateTime? chosen;
  final DateTime? paid;
  final DateTime? ended;

  /// Whether the work had begun, which a rejected order does not say by its status.
  final bool started;

  /// Whether the money of a refused order went back.
  final bool refunded;

  /// The order was paid before it was placed.
  OrbitStage get stage => orderStage(status, isPaid: true);
}

class _Placed extends ConsumerStatefulWidget {
  const _Placed(this.order, {required this.ringKey, required this.handedOver, required this.landed});

  final PlacedOrder order;
  final GlobalKey ringKey;

  /// Whether the Pay button turns into the ring. Without one the page before showed the ring at its paid stage already.
  final bool handedOver;
  final bool landed;

  @override
  ConsumerState<_Placed> createState() => _PlacedState();
}

class _PlacedState extends ConsumerState<_Placed> {
  @override
  void initState() {
    super.initState();
    if (widget.landed) Haptics.success();
  }

  @override
  void didUpdateWidget(_Placed old) {
    super.didUpdateWidget(old);
    if (!old.landed && widget.landed) Haptics.success();
  }

  /// What the shop says of the order, or why it could not be read yet, and how to ask again.
  (_Progress?, Object?, Future<Failure?> Function()) _read() {
    if (widget.order.id case final id?) {
      final answer = ref.watch(merchantOrderProvider(id));
      return (
        switch (answer.value) {
          final detail? => _Progress.ofMerchant(detail),
          null => null,
        },
        answer.error,
        ref.read(merchantOrderProvider(id).notifier).refresh,
      );
    }
    final token = widget.order.token!;
    final answer = ref.watch(trackedOrderProvider(token));
    return (
      switch (answer.value) {
        final order? => _Progress.ofCustomer(order),
        null => null,
      },
      answer.error,
      ref.read(trackedOrderProvider(token).notifier).refresh,
    );
  }

  @override
  Widget build(BuildContext context) {
    final PlacedOrder(:id, :token, :service, :type) = widget.order;
    final landed = widget.landed;
    final colors = context.colors;
    final (read, failure, readAgain) = _read();
    final progress = read ?? const _Progress();
    final art = widget.order.art ?? ServiceArt(type: type, title: service);
    final MediaQueryData(:size, :viewPadding) = MediaQuery.of(context);
    // A phone with little room gives it to the words.
    final ring = size.height < 700 ? 214.0 : 300.0;
    final above = ring * 22 / 300;
    return AppPage(
      color: colors.stage,
      overDark: true,
      child: Stage(
        edge: false,
        glowHeight: 250,
        ringLight: RingLight(
          centre: Offset(size.width / 2, viewPadding.top + 56 - above + ring / 2),
          radius: ring * 2 / 3,
          strength: 0.17,
        ),
        child: Column(
          children: [
            TopBar(id == null ? 'Your order' : 'Order #$id', close: true, color: AppColors.onStage),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(28, 0, 28, 16),
                child: Column(
                  children: [
                    // The ring is flatter than its square: the texts around it come closer.
                    SizedBox(
                      height: ring * 244 / 300,
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.topCenter,
                        children: [
                          Positioned(
                            top: -above,
                            child: OrderOrbit(
                              key: widget.ringKey,
                              size: ring,
                              stage: progress.stage,
                              from: widget.handedOver ? 0 : OrbitStage.paid.travelled,
                              play: landed,
                              mark: true,
                              fills: art.fills,
                              child: ServicePicture(art, width: 116),
                            ),
                          ),
                        ],
                      ),
                    ),
                    RiseIn(
                      play: landed,
                      child: _Words(progress, merchant: token == null),
                    ),
                    const SizedBox(height: 26),
                    RiseIn(
                      play: landed,
                      order: 3,
                      // The lines fill once the list is there to be seen.
                      child: StepList(_steps(progress), onStage: true, play: landed, wait: Motion.enter),
                    ),
                    if (read == null && failure != null) _NotRead(failure, onRetry: readAgain),
                  ],
                ),
              ),
            ),
            NoticeFloor(
              child: Padding(
                padding: EdgeInsets.fromLTRB(AppPage.side, 8, AppPage.side, 10 + viewPadding.bottom),
                child: RiseIn(
                  play: landed,
                  order: 6,
                  child: Calm(
                    signal: landed,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 4,
                      children: [
                        AppButton(
                          switch (progress.status) {
                            OrderStatus.completed => 'See the result',
                            OrderStatus.rejected => 'See the order',
                            _ => 'Follow the order',
                          },
                          kind: ButtonKind.stage,
                          onTap: () => Go.of(context).to(AppDestination.order(token ?? '$id'), replace: true),
                        ),
                        AppButton(
                          'Back to home',
                          kind: ButtonKind.text,
                          color: AppColors.onStage,
                          onTap: () => Go.of(context).to(const AppDestination.home()),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static List<OrderStep> _steps(_Progress progress) {
    final _Progress(:status, :chosen, :paid, :ended, :started) = progress;
    final (work, workState) = switch (status) {
      OrderStatus.pending || OrderStatus.unknown => ('Waiting to start', StepPhase.now),
      OrderStatus.processing => ('Processing', StepPhase.now),
      OrderStatus.completed || OrderStatus.rejected => ('Processing', StepPhase.done),
    };
    final (last, lastState) = switch (status) {
      OrderStatus.completed => ('Delivered', StepPhase.done),
      OrderStatus.rejected => ('Rejected', StepPhase.refused),
      _ => ('Delivered', StepPhase.next),
    };
    OrderStep dated(String title, StepPhase state, DateTime? moment) =>
        OrderStep(title, state: state, end: moment == null ? null : clockTimeUtc(moment));

    return [
      dated('Service chosen', StepPhase.done, chosen),
      dated('Payment confirmed', StepPhase.done, paid),
      if (status != OrderStatus.rejected || started)
        OrderStep(work, state: workState, end: workState == StepPhase.now ? 'Now' : null),
      lastState == StepPhase.next ? OrderStep(last, state: lastState, end: 'Next') : dated(last, lastState, ended),
    ];
  }
}

/// How the order stands, in words. A change is read out by itself.
class _Words extends StatelessWidget {
  const _Words(this.progress, {required this.merchant});

  final _Progress progress;
  final bool merchant;

  @override
  Widget build(BuildContext context) {
    final _Progress(:status, :delivery, :refunded) = progress;
    final within = deliveredWithin(delivery);
    // Emails about a result are the shop's rule for customers, and off for merchants until they turn them on.
    final later = [
      if (within == null) ?deliverySentence(delivery),
      'You can close the app.',
      merchant ? 'The result waits in your orders.' : 'We email you when the result is in.',
    ].join('\n');
    final state = status == OrderStatus.pending ? 'Order placed' : orderStatusText(status);
    final (title, text) = switch (status) {
      OrderStatus.pending || OrderStatus.unknown => (within ?? 'We received your order', later),
      OrderStatus.processing => (within ?? 'We are working on it', later),
      OrderStatus.completed => ('Your order is complete', 'The result is ready.'),
      OrderStatus.rejected => (
        'We could not complete this order',
        !refunded
            ? 'Open the order to see why.'
            : merchant
            ? 'The amount was returned to your wallet.'
            : 'Your payment was returned.',
      ),
    };
    return Semantics(
      container: true,
      liveRegion: true,
      child: AnimatedSwitcher(
        duration: context.motion(Motion.enter),
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          children: [
            for (final words in previous) ExcludeSemantics(child: words),
            ?current,
          ],
        ),
        child: Column(
          key: ValueKey((state, title, text)),
          children: [
            Text(
              state,
              textAlign: TextAlign.center,
              // Gold says that something goes on or went well.
              style: AppType.bodyStrong.copyWith(
                color: status == OrderStatus.rejected ? context.colors.stageInkSoft : AppColors.gold,
              ),
            ),
            const SizedBox(height: 4),
            Heading(Text(title, textAlign: TextAlign.center, style: AppType.stageTitle), apart: false),
            const SizedBox(height: 8),
            Text(
              text,
              textAlign: TextAlign.center,
              style: AppType.body.copyWith(color: context.colors.stageInkSoft),
            ),
          ],
        ),
      ),
    );
  }
}

/// The order was placed all the same: only its newest state is missing.
class _NotRead extends StatelessWidget {
  const _NotRead(this.failure, {required this.onRetry});

  final Object failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final failure = this.failure;
    final problem = failure is Failure ? failure : const InvalidResponseFailure();
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Semantics(
        container: true,
        liveRegion: true,
        child: Column(
          children: [
            Text(
              'We could not load the newest state of your order. ${failureText(problem)}',
              textAlign: TextAlign.center,
              style: AppType.small.copyWith(color: context.colors.stageInkSoft),
            ),
            LinkButton('Try again', color: AppColors.onStage, onTap: onRetry),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/plate.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

/// The word for where an order stands.
String orderStatusText(OrderStatus status) => switch (status) {
  OrderStatus.pending => 'Pending',
  OrderStatus.processing => 'Processing',
  OrderStatus.completed => 'Completed',
  OrderStatus.rejected => 'Rejected',
  // A status this version of the app does not know yet is still on its way.
  OrderStatus.unknown => 'In progress',
};

/// One order as the list shows it, whether it is a merchant's, a customer's or one a visitor keeps on this phone.
@immutable
final class OrderEntry {
  const OrderEntry({
    required this.id,
    required this.status,
    required this.service,
    required this.time,
    this.type = ServiceType.unknown,
    this.number,
    this.delivery,
    this.extra,
    this.price,
    this.onTap,
  });

  /// What the row is known by while the list changes. Never the token that opens a guest's order.
  final Object id;
  final OrderStatus status;
  final String service;
  final ServiceType type;

  /// When it was placed.
  final String time;
  final String? number;

  /// How long a running order takes, where that is known; else its [time] stands there.
  final String? delivery;

  /// One more fact under a finished order, such as its tax or how a verification stands.
  final String? extra;
  final String? price;

  /// Null when the order has no page.
  final VoidCallback? onTap;

  ServiceArt get _art => ServiceArt(type: type, title: service);
}

/// A row that opens its order, or a plain one when there is nothing to open.
class _Opens extends StatelessWidget {
  const _Opens({required this.onTap, required this.child, this.row = false, this.radius = BorderRadius.zero});

  final VoidCallback? onTap;
  final bool row;
  final BorderRadius radius;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      onTap == null ? MergeSemantics(child: child) : Pressable(onTap: onTap, row: row, radius: radius, child: child);
}

/// An order that is still on its way, on the dark stage of all of them. Its ring moves on when a live event changes the status.
class RunningOrderRow extends StatelessWidget {
  const RunningOrderRow(this.order, {required this.onOver, super.key});

  final OrderEntry order;

  /// The order ended while it was on screen and its ring has told it.
  final VoidCallback onOver;

  @override
  Widget build(BuildContext context) {
    final soft = context.colors.stageInkSoft;
    final large = context.largeText;
    return _Opens(
      onTap: order.onTap,
      radius: BorderRadius.circular(22),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 88),
        child: Padding(
          padding: const EdgeInsets.only(left: 6, right: 14),
          child: Row(
            children: [
              OrderOrbit(
                size: 84,
                stage: switch (order.status) {
                  OrderStatus.pending => OrbitStage.pending,
                  OrderStatus.processing || OrderStatus.unknown => OrbitStage.processing,
                  OrderStatus.completed => OrbitStage.completed,
                  OrderStatus.rejected => OrbitStage.rejected,
                },
                fills: order._art.fills,
                onOver: onOver,
                child: order._art.picture(width: 84),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 8,
                        children: [
                          // The row is read out when its order ends, and not every row of a list that opens.
                          Semantics(
                            liveRegion: !order.status.isOpen,
                            child: Text(
                              orderStatusText(order.status),
                              style: AppType.captionStrong.copyWith(color: AppColors.gold),
                            ),
                          ),
                          if (order.number case final number?)
                            Text(
                              number,
                              style: AppType.caption.tabular.copyWith(fontWeight: FontWeight.w500, color: soft),
                            ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        order.service,
                        maxLines: large ? null : 2,
                        overflow: large ? null : TextOverflow.ellipsis,
                        style: AppType.cardTitle.copyWith(color: AppColors.onStage),
                      ),
                      const SizedBox(height: 3),
                      Text(order.delivery ?? order.time, style: AppType.caption.copyWith(color: soft)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// An order that is over: its picture with a check or a cross, its number and time, what it cost and how it ended.
class FinishedOrderRow extends StatelessWidget {
  const FinishedOrderRow(this.order, {required this.first, required this.last, super.key});

  /// The corners of the card that holds the rows.
  static const corner = Radius.circular(20);

  final OrderEntry order;
  final bool first;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final large = context.largeText;
    final done = order.status == OrderStatus.completed;
    final quiet = AppType.caption.tabular.copyWith(color: colors.inkFaint);
    final price = order.price == null
        ? null
        : Text(order.price!, style: AppType.buttonSmall.tabular.copyWith(color: colors.ink));
    final status = Text(
      orderStatusText(order.status),
      style: AppType.captionStrong.copyWith(color: done ? colors.success : colors.danger),
    );
    final corners = BorderRadius.vertical(top: first ? corner : Radius.zero, bottom: last ? corner : Radius.zero);
    final row = _Opens(
      onTap: order.onTap,
      row: true,
      radius: corners,
      child: Container(
        constraints: const BoxConstraints(minHeight: 84),
        padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
        decoration: first
            ? null
            : BoxDecoration(
                border: Border(top: BorderSide(color: colors.line)),
              ),
        child: Row(
          children: [
            _MarkedPlate(order._art, done: done),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    order.service,
                    maxLines: large ? null : 2,
                    overflow: large ? null : TextOverflow.ellipsis,
                    style: AppType.cardTitle.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text([?order.number, order.time].join(' · '), style: quiet),
                  if (order.extra case final extra?) Text(extra, style: quiet),
                  if (large) ...[
                    const SizedBox(height: 4),
                    Wrap(spacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [?price, status]),
                  ],
                ],
              ),
            ),
            if (!large) ...[
              const SizedBox(width: 12),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (price != null) ...[price, const SizedBox(height: 4)],
                  status,
                ],
              ),
            ],
          ],
        ),
      ),
    );
    if (!first && !last) return row;
    return CustomPaint(
      foregroundPainter: first ? TopLight(corners, colors.sheen) : null,
      child: ClipRRect(borderRadius: corners, child: row),
    );
  }
}

class _MarkedPlate extends StatelessWidget {
  const _MarkedPlate(this.art, {required this.done});

  final ServiceArt art;
  final bool done;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Plate(size: 50, line: true, fills: art.fills, child: art.picture(width: 50)),
        Positioned(
          right: -6,
          bottom: -6,
          child: Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: done ? AppColors.markDone : AppColors.markRefused,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: context.colors.surface, spreadRadius: 3)],
            ),
            child: AppIcon(done ? LucideIcons.check : LucideIcons.x, size: 13, stroke: 3, color: AppColors.onStage),
          ),
        ),
      ],
    ),
  );
}

/// The shape of the list while it is read, with its rows where the finished orders come.
class OrderBones extends StatelessWidget {
  const OrderBones({super.key});

  @override
  Widget build(BuildContext context) => Breathing(
    label: 'Loading your orders',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(
          height: 54,
          child: Align(alignment: Alignment(-1, 0.25), child: Bone(width: 104, height: 14)),
        ),
        Surface(
          child: Column(
            children: [
              for (var i = 0; i < 5; i++)
                Container(
                  height: 84,
                  padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
                  decoration: i == 0
                      ? null
                      : BoxDecoration(
                          border: Border(top: BorderSide(color: context.colors.line)),
                        ),
                  child: const Row(
                    children: [
                      Bone(width: 50, height: 50, radius: 14),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FractionallySizedBox(widthFactor: 0.9, child: Bone()),
                            SizedBox(height: 8),
                            Bone(width: 118, height: 10),
                          ],
                        ),
                      ),
                      SizedBox(width: 28),
                      Bone(width: 52, height: 13),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

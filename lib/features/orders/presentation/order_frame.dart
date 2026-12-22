import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/account_marks.dart';
import 'package:imei_hub/app/ui/common/order_words.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/between.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:material_ui/material_ui.dart';

/// What the head of an order's page says.
@immutable
final class OrderHeadline {
  const OrderHeadline({
    required this.status,
    required this.isPaid,
    required this.service,
    required this.type,
    required this.waitingFor,
    this.ended,
  });

  final OrderStatus status;

  /// A new order whose money is there is one stage further than one without.
  final bool isPaid;
  final String service;
  final ServiceType type;

  /// The title while the order runs, for example "Delivered within 2 days".
  final String waitingFor;

  /// When the order was over, and how long it took.
  final String? ended;

  bool get isOver => !status.isOpen;

  OrbitStage get stage => orderStage(status, isPaid: isPaid);
  String get state => orderStatusText(status);
}

/// The page of one order: the dark head with its ring, and under it what belongs to the state of the order.
///
/// An order that was over before has a small head. One that ends while it is looked at keeps the large one: its ring closes there,
/// and only then the result or the refund rises.
class OrderFrame extends ConsumerStatefulWidget {
  const OrderFrame({
    required this.orderKey,
    required this.title,
    required this.action,
    required this.headline,
    required this.onRefresh,
    required this.running,
    required this.over,
    super.key,
    this.bottom,
  });

  /// What [ToldEnds] knows the order by.
  final Object orderKey;
  final String title;

  /// The button at the end of the bar.
  final Widget action;
  final OrderHeadline headline;
  final Future<void> Function() onRefresh;

  /// The cards of the page until the ring has told that the order is over.
  final List<Widget> running;

  /// The cards from then on.
  final List<Widget> over;

  /// The buttons under a page of an order that is over.
  final Widget? bottom;

  @override
  ConsumerState<OrderFrame> createState() => _OrderFrameState();
}

class _OrderFrameState extends ConsumerState<OrderFrame> {
  late bool _wasOver = widget.headline.isOver;
  late bool _told = _wasOver;

  /// The cards as they were while the order ran: no row is taken out under the eye while the ring closes.
  late List<Widget> _running = widget.running;

  @override
  void didUpdateWidget(OrderFrame old) {
    super.didUpdateWidget(old);
    // A finished order can be opened again by the team.
    if (widget.headline.isOver) return;
    if (old.headline.isOver) ref.read(toldEndsProvider).forget(widget.orderKey);
    _wasOver = _told = false;
    _running = widget.running;
  }

  void _tellEnd() {
    ref.read(toldEndsProvider).add(widget.orderKey);
    setState(() => _told = true);
  }

  /// Rises after the ring; on a page that opened with the order over, everything is simply there.
  Widget _news(int index, Widget child) => _wasOver || !_told ? child : RiseIn(order: 2 * index, child: child);

  @override
  Widget build(BuildContext context) {
    final bottom = _told ? widget.bottom : null;
    // Two large buttons would take half of a small phone away from the page: there they are its last part.
    final apart = bottom != null && !context.largeText;
    final parts = [...(_told ? widget.over : _running), if (bottom != null && !apart) bottom];
    return AppPage(
      bottom: apart ? _news(parts.length, BottomBar(child: bottom)) : null,
      // The context inside the page: a lower bar already took the system's own out of the distances.
      child: Builder(
        builder: (context) {
          final padding = MediaQuery.paddingOf(context);
          return PullToRefresh(
            onRefresh: widget.onRefresh,
            top: padding.top,
            onStage: true,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Column(
                children: [
                  _OrderHead(widget, small: _wasOver, onOver: _tellEnd),
                  Padding(
                    padding: EdgeInsets.fromLTRB(AppPage.side, _wasOver ? 16 : 14, AppPage.side, 24 + padding.bottom),
                    child: AnimatedSwitcher(
                      duration: context.motion(Motion.enter),
                      reverseDuration: context.motion(Motion.exit),
                      layoutBuilder: _fromTheTop,
                      child: Column(
                        key: ValueKey(_told),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (index, part) in parts.indexed) ...[
                            if (index > 0) const SizedBox(height: 12),
                            _news(index, part),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

Widget _fromTheTop(Widget? current, List<Widget> previous) =>
    Stack(alignment: Alignment.topCenter, children: [...previous, ?current]);

class _OrderHead extends StatelessWidget {
  const _OrderHead(this.page, {required this.small, required this.onOver});

  static const _bar = 56.0;

  final OrderFrame page;
  final bool small;
  final VoidCallback onOver;

  static String _spoken(OrbitStage stage) => switch (stage) {
    OrbitStage.pending => 'The order is in its first of four stages',
    OrbitStage.paid => 'The order is in its second of four stages',
    OrbitStage.processing => 'The order is in its third of four stages',
    OrbitStage.completed => 'The order is complete',
    OrbitStage.rejected => 'The order was rejected',
  };

  @override
  Widget build(BuildContext context) {
    final headline = page.headline;
    final view = MediaQuery.sizeOf(context);
    final top = MediaQuery.paddingOf(context).top;
    // Beside a ring there is no room for large words.
    final beside = small && !context.largeText;
    final size = small
        ? 138.0
        : view.height < 700
        ? 164.0
        : 214.0;
    // The bars around a large ring reach into its empty corners.
    final (above, below) = beside ? (0.0, 0.0) : (size * 0.084, size * 0.103);
    final art = ServiceArt(type: headline.type, title: headline.service);
    final ring = Semantics(
      container: true,
      image: true,
      label: _spoken(headline.stage),
      child: OrderOrbit(
        size: size,
        stage: headline.stage,
        mark: true,
        fills: art.fills,
        onOver: onOver,
        child: art.picture(width: size / 2),
      ),
    );
    return Between(
      on: headline.status == OrderStatus.rejected,
      duration: Motion.ring,
      builder: (context, refused, child) => Stage(
        radius: Stage.headCorners,
        glowHeight: small ? 110 : 150,
        glowStrength: 0.34 - 0.14 * refused,
        ringLight: RingLight(
          centre: beside
              ? Offset(8 + size / 2, top + _bar + 4 + size / 2)
              : Offset(view.width / 2, top + _bar - above + size / 2),
          radius: small ? 130 : 160,
          strength: 0.16 * (1 - refused),
        ),
        child: child!,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TopBar(page.title, color: AppColors.onStage, actions: [page.action]),
          if (beside)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 16, 22),
              child: Row(
                children: [
                  ring,
                  const SizedBox(width: 14),
                  Expanded(child: _Words(headline, beside: true)),
                ],
              ),
            )
          else ...[
            SizedBox(
              height: size - above - below,
              child: OverflowBox(
                maxHeight: size,
                alignment: Alignment(0, 2 * above / (above + below) - 1),
                child: Center(child: ring),
              ),
            ),
            Padding(padding: const EdgeInsets.fromLTRB(28, 0, 28, 20), child: _Words(headline, beside: false)),
          ],
        ],
      ),
    );
  }
}

/// The state of the order in words. It is read out when it changes by itself.
class _Words extends StatelessWidget {
  const _Words(this.headline, {required this.beside});

  final OrderHeadline headline;
  final bool beside;

  @override
  Widget build(BuildContext context) {
    final soft = context.colors.stageInkSoft;
    final over = headline.isOver;
    final align = beside ? TextAlign.start : TextAlign.center;
    final lines = context.largeText ? null : (beside ? 4 : 2);
    final service = Text(
      headline.service,
      textAlign: align,
      maxLines: lines,
      overflow: lines == null ? null : TextOverflow.ellipsis,
      style: beside ? AppType.smallStrong : AppType.small.copyWith(color: soft),
    );
    final title = Heading(
      Text(over ? headline.state : headline.waitingFor, textAlign: align, style: AppType.title),
      apart: false,
    );
    return AnimatedSwitcher(
      duration: context.motion(Motion.change),
      layoutBuilder: _fromTheTop,
      child: Semantics(
        key: ValueKey(headline.status),
        container: true,
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: beside
              ? [
                  title,
                  if (headline.ended case final ended?) ...[
                    const SizedBox(height: 3),
                    Text(ended, style: AppType.small.copyWith(color: soft)),
                  ],
                  const SizedBox(height: 8),
                  service,
                ]
              : [
                  if (over ? headline.ended : headline.state case final state?)
                    Text(
                      state,
                      textAlign: align,
                      style: AppType.bodyStrong.copyWith(color: over ? soft : AppColors.gold),
                    ),
                  const SizedBox(height: 2),
                  title,
                  const SizedBox(height: 6),
                  service,
                ],
        ),
      ),
    );
  }
}

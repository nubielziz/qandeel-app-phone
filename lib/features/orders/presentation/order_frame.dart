import 'dart:async';

import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/between.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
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

  OrbitStage get stage => switch (status) {
    OrderStatus.pending || OrderStatus.unknown => isPaid ? OrbitStage.paid : OrbitStage.pending,
    OrderStatus.processing => OrbitStage.processing,
    OrderStatus.completed => OrbitStage.completed,
    OrderStatus.rejected => OrbitStage.rejected,
  };

  String get state => switch (status) {
    OrderStatus.pending => 'Pending',
    OrderStatus.processing => 'Processing',
    OrderStatus.completed => 'Completed',
    OrderStatus.rejected => 'Rejected',
    OrderStatus.unknown => 'In progress',
  };
}

/// The page of one order: the dark head with its ring, and under it what belongs to the state of the order.
///
/// An order that was over before has a small head. One that ends while it is looked at keeps the large one: its ring closes there,
/// and only then the result or the refund rises.
class OrderFrame extends StatefulWidget {
  const OrderFrame({
    required this.title,
    required this.action,
    required this.headline,
    required this.onRefresh,
    required this.content,
    super.key,
    this.bottom,
  });

  final String title;

  /// The button at the end of the bar.
  final Widget action;
  final OrderHeadline headline;
  final Future<void> Function() onRefresh;

  /// The cards of the page. [isOver] is false until the ring has told that the order is over.
  final List<Widget> Function(BuildContext context, {required bool isOver}) content;

  /// The buttons under a page of an order that is over.
  final Widget? bottom;

  @override
  State<OrderFrame> createState() => _OrderFrameState();
}

class _OrderFrameState extends State<OrderFrame> {
  final _scroll = ScrollController();

  late final Timer _minute;

  late bool _wasOver = widget.headline.isOver;
  late bool _told = _wasOver;

  @override
  void initState() {
    super.initState();
    // The steps say how long ago something happened.
    _minute = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!widget.headline.isOver) setState(() {});
    });
  }

  @override
  void didUpdateWidget(OrderFrame old) {
    super.didUpdateWidget(old);
    // A finished order can be opened again by the team.
    if (!widget.headline.isOver) _wasOver = _told = false;
  }

  @override
  void dispose() {
    _minute.cancel();
    _scroll.dispose();
    super.dispose();
  }

  /// Rises after the ring; on a page that opened with the order over, everything is simply there.
  Widget _news(int index, Widget child) => _wasOver || !_told ? child : RiseIn(order: 2 * index, child: child);

  @override
  Widget build(BuildContext context) {
    final bottom = _told ? widget.bottom : null;
    // Two large buttons would take half of a small phone away from the page: there they are its last part.
    final apart = bottom != null && !context.largeText;
    final parts = [...widget.content(context, isOver: _told), if (bottom != null && !apart) bottom];
    return AppPage(
      bottom: apart ? _news(parts.length, BottomBar(child: bottom)) : null,
      child: LayoutBuilder(
        builder: (context, room) {
          final colors = context.colors;
          final padding = MediaQuery.paddingOf(context);
          return Stack(
            children: [
              // Seen while the page is pulled down.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: room.maxHeight / 2,
                child: ColoredBox(color: colors.stage),
              ),
              PullToRefresh(
                onRefresh: widget.onRefresh,
                top: padding.top,
                child: SingleChildScrollView(
                  controller: _scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: Container(
                    color: colors.page,
                    constraints: BoxConstraints(minHeight: room.maxHeight),
                    child: Column(
                      children: [
                        _OrderHead(widget, small: _wasOver, onOver: () => setState(() => _told = true)),
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            AppPage.side,
                            _wasOver ? 16 : 14,
                            AppPage.side,
                            24 + padding.bottom,
                          ),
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
                ),
              ),
              Positioned(top: 0, left: 0, right: 0, height: padding.top, child: _StatusBar(_scroll)),
            ],
          );
        },
      ),
    );
  }
}

Widget _fromTheTop(Widget? current, List<Widget> previous) =>
    Stack(alignment: Alignment.topCenter, children: [...previous, ?current]);

/// The ground of the phone's own signs. They are light over the head, so it stays dark once the head was scrolled away.
class _StatusBar extends StatelessWidget {
  const _StatusBar(this.scroll);

  /// The way after which it is dark.
  static const _way = 56.0;

  final ScrollController scroll;

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value: systemBars(context, overDark: true, ground: context.colors.page),
    child: IgnorePointer(
      child: ListenableBuilder(
        listenable: scroll,
        builder: (context, _) {
          final gone = scroll.hasClients ? scroll.offset : 0.0;
          return ColoredBox(color: context.colors.stage.withValues(alpha: (gone / _way).clamp(0, 1)));
        },
      ),
    ),
  );
}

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
    final title = Semantics(
      header: true,
      child: Text(over ? headline.state : headline.waitingFor, textAlign: align, style: AppType.title),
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

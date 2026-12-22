import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/orbit/orbit_shape.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';

/// Turns the Pay button of the page before into the ball that starts the ring of a new order.
///
/// It is the root of the page that says "Order placed", which is opened with [route] and fades in under the shape. The page puts
/// `ringKey` on its ring and lets the ring play once the ball has landed.
class PayHandover extends StatefulWidget {
  const PayHandover({required this.from, required this.builder, super.key});

  /// Where the button was on the screen; null when there was none, for example after a payment in the browser.
  final Rect? from;
  final Widget Function(BuildContext context, GlobalKey ringKey, {required bool landed}) builder;

  /// The order page appears under the shrinking button instead of sliding over it.
  static Route<T> route<T>(WidgetBuilder page) => PageRouteBuilder<T>(
    transitionDuration: Motion.enter,
    reverseTransitionDuration: Motion.exit,
    pageBuilder: (context, _, _) => page(context),
  );

  @override
  State<PayHandover> createState() => _PayHandoverState();
}

/// Around the Pay button: gives its place to the page that takes over, and takes the button away as soon as the shape is there.
class HandoverSource extends StatefulWidget {
  const HandoverSource({required this.child, super.key});

  final Widget child;

  @override
  State<HandoverSource> createState() => HandoverSourceState();
}

class HandoverSourceState extends State<HandoverSource> {
  bool _gone = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Whoever comes back to this page finds the button again.
    if (ModalRoute.isCurrentOf(context) ?? true) _gone = false;
  }

  /// Call it right before the order page is pushed. Null when the button is not on the screen.
  Rect? leave() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    // The page that takes over is laid out in this frame and seen in the next one.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _gone = true);
    });
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  Widget build(BuildContext context) => Visibility(
    visible: !_gone,
    maintainState: true,
    maintainAnimation: true,
    maintainSize: true,
    child: widget.child,
  );
}

class _PayHandoverState extends State<PayHandover> with SingleTickerProviderStateMixin {
  final _ring = GlobalKey();
  final _self = GlobalKey();
  late final AnimationController _way = AnimationController(vsync: this, duration: Motion.handover);
  bool _landed = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.from == null || context.stillMotion) {
      _landed = true;
    } else {
      _way.forward().whenComplete(() {
        if (mounted) setState(() => _landed = true);
      });
    }
  }

  @override
  void dispose() {
    _way.dispose();
    super.dispose();
  }

  /// The start of the ring and the size of its ball, in the coordinates of this widget.
  (Offset, double)? _target() {
    final (ring, self) = (_ring.currentContext?.findRenderObject(), _self.currentContext?.findRenderObject());
    if (ring is! RenderBox || self is! RenderBox || !ring.hasSize) return null;
    final shape = OrbitShape.box(ring.size.width);
    return (ring.localToGlobal(shape.at(0), ancestor: self), shape.ballRadius(0));
  }

  @override
  Widget build(BuildContext context) {
    final page = ModalRoute.of(context)!.animation!;
    final shown = page.drive(CurveTween(curve: Motion.enterCurve));
    return Stack(
      key: _self,
      fit: StackFit.expand,
      children: [
        FadeTransition(
          opacity: shown,
          child: widget.builder(context, _ring, landed: _landed),
        ),
        if (!_landed)
          IgnorePointer(
            child: AnimatedBuilder(
              animation: page,
              // The button itself does not fade in, but the ball leaves with a page that is closed again.
              builder: (context, child) =>
                  Opacity(opacity: page.status == AnimationStatus.reverse ? shown.value : 1, child: child),
              child: CustomPaint(painter: _ButtonToBall(_way, widget.from!, _target, context.colors.primary)),
            ),
          ),
      ],
    );
  }
}

class _ButtonToBall extends CustomPainter {
  _ButtonToBall(this.way, this.button, this.target, this.color) : super(repaint: way);

  static const _radius = 16.0;

  final Animation<double> way;
  final Rect button;
  final (Offset, double)? Function() target;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final end = target();
    if (end == null) return;
    final (place, ball) = end;
    final shrunk = Motion.handoverShrinks.transform(way.value);
    final flown = Motion.handoverFlies.transform(way.value);
    final box = Rect.fromCenter(
      center: Offset.lerp(button.center, place, flown)!,
      width: lerpDouble(button.width, 2 * ball, shrunk)!,
      height: lerpDouble(button.height, 2 * ball, shrunk)!,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, Radius.circular(lerpDouble(_radius, ball, shrunk)!)),
      Paint()..color = Color.lerp(color, AppColors.gold, flown)!,
    );
  }

  @override
  bool shouldRepaint(_ButtonToBall old) => old.button != button || old.color != color;
}

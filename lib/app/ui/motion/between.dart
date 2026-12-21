import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';

/// Goes from 0 to 1 while [on] is true and back while it is false, from wherever it is.
///
/// Parts mix their colours by this number instead of animating the colours themselves, which would lag behind the fade of the
/// theme.
class Between extends StatelessWidget {
  const Between({required this.on, required this.builder, super.key, this.duration = Motion.change, this.child});

  final bool on;
  final Duration duration;
  final ValueWidgetBuilder<double> builder;
  final Widget? child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: on ? 1 : 0),
    duration: context.motion(duration),
    curve: Motion.changeCurve,
    builder: builder,
    child: child,
  );
}

/// As [Between], with a spring: for a pill or a knob that slides. The number may pass its end a little.
class SpringBetween extends StatefulWidget {
  const SpringBetween({required this.target, required this.builder, super.key, this.spring, this.child});

  final double target;
  final SpringDescription? spring;
  final ValueWidgetBuilder<double> builder;
  final Widget? child;

  @override
  State<SpringBetween> createState() => _SpringBetweenState();
}

class _SpringBetweenState extends State<SpringBetween> with SingleTickerProviderStateMixin {
  late final AnimationController _place = AnimationController.unbounded(vsync: this, value: widget.target);

  @override
  void didUpdateWidget(SpringBetween old) {
    super.didUpdateWidget(old);
    if (old.target == widget.target) return;
    if (context.stillMotion) {
      _place.value = widget.target;
    } else {
      _place.springTo(widget.target, widget.spring ?? Motion.slide);
    }
  }

  @override
  void dispose() {
    _place.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _place,
    builder: (context, child) => widget.builder(context, _place.value, child),
    child: widget.child,
  );
}

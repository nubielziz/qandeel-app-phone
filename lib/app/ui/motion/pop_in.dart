import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';

/// Lets something small come by growing into its place: a digit that was typed. Several of them follow each other by their
/// [order].
class PopIn extends StatefulWidget {
  const PopIn({required this.child, super.key, this.order = 0, this.play = true});

  final Widget child;
  final int order;

  /// False where the thing is simply there.
  final bool play;

  @override
  State<PopIn> createState() => _PopInState();
}

class _PopInState extends State<PopIn> with SingleTickerProviderStateMixin {
  static const _small = 0.6;

  late final AnimationController _way = AnimationController(
    vsync: this,
    duration: Motion.step * widget.order + Motion.tab,
    value: widget.play ? 0 : 1,
  );
  late final CurvedAnimation _shown = CurvedAnimation(
    parent: _way,
    curve: Interval(1 - Motion.tab.inMicroseconds / _way.duration!.inMicroseconds, 1, curve: Motion.enterCurve),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_way.isCompleted) return;
    context.stillMotion ? _way.value = 1 : _way.forward();
  }

  @override
  void dispose() {
    _shown.dispose();
    _way.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _shown,
    child: ScaleTransition(
      scale: _shown.drive(Tween(begin: _small, end: 1)),
      child: widget.child,
    ),
  );
}

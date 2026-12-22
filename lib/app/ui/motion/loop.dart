import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/seen.dart';

/// Repeats an animation while its part is on screen.
///
/// Only loading and waiting may loop. The loop rests under another page, scrolled out of sight, in the background and
/// when animations are off; it then stands at [rest].
class Loop extends StatefulWidget {
  const Loop({
    required this.period,
    required this.builder,
    super.key,
    this.back = false,
    this.rest = 0,
    this.running = true,
  });

  final Duration period;

  /// Whether every second round runs backwards.
  final bool back;
  final double rest;
  final bool running;
  final Widget Function(BuildContext context, Animation<double> loop) builder;

  @override
  State<Loop> createState() => _LoopState();
}

class _LoopState extends State<Loop> with SingleTickerProviderStateMixin, SightState {
  late final AnimationController _loop = AnimationController(vsync: this, duration: widget.period, value: widget.rest);
  bool _runs = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(Loop old) {
    super.didUpdateWidget(old);
    _loop.duration = widget.period;
    _update();
  }

  @override
  void onSight() => _update();

  void _update() {
    final run = widget.running && inSight && !context.stillMotion;
    if (context.stillMotion || (!widget.running && !inSight)) _loop.value = widget.rest;
    if (run == _runs) return;
    _runs = run;
    if (run) {
      _loop.repeat(reverse: widget.back);
    } else if (widget.running || !inSight || context.stillMotion) {
      _loop.stop();
    } else {
      // Its work is over while it is seen: it goes to its rest instead of jumping there. A round ends as it begins, so from the
      // second half of one it is nearer to go on.
      final ahead = !widget.back && widget.rest == 0 && _loop.value > 0.5;
      _loop.animateTo(ahead ? 1 : widget.rest, duration: Motion.change);
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _loop);
}

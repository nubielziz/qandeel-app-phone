import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';

/// Repeats an animation while its part is on screen.
///
/// Only loading, scanning and waiting may loop. The loop rests under another page, scrolled out of sight, in the background and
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

class _LoopState extends State<Loop> with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(vsync: this, duration: widget.period, value: widget.rest);
  ScrollPosition? _scroll;
  bool _seen = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scroll = Scrollable.maybeOf(context)?.position;
    if (scroll != _scroll) {
      _scroll?.removeListener(_look);
      _scroll = scroll?..addListener(_look);
      // It may be built below the edge of the screen.
      if (scroll != null) WidgetsBinding.instance.addPostFrameCallback((_) => _look());
    }
    _update();
  }

  @override
  void didUpdateWidget(Loop old) {
    super.didUpdateWidget(old);
    _loop.duration = widget.period;
    _update();
  }

  /// Whether any of the part is inside the list it scrolls in.
  void _look() {
    if (!mounted) return;
    final box = context.findRenderObject();
    final view = _scroll?.context.notificationContext?.findRenderObject();
    if (box is! RenderBox || view is! RenderBox || !box.attached || !box.hasSize || !view.hasSize) return;
    final place = box.localToGlobal(Offset.zero, ancestor: view) & box.size;
    final seen = place.overlaps(Offset.zero & view.size);
    if (seen == _seen) return;
    _seen = seen;
    _update();
  }

  void _update() {
    final run = widget.running && _seen && !context.stillMotion;
    if (run == _loop.isAnimating) return;
    if (run) {
      _loop.repeat(reverse: widget.back);
    } else {
      _loop.stop();
      if (!widget.running || context.stillMotion) _loop.value = widget.rest;
    }
  }

  @override
  void dispose() {
    _scroll?.removeListener(_look);
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _loop);
}

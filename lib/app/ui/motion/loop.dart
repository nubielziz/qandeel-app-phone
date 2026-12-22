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
  ScrollableState? _list;
  bool _seen = true;
  bool _runs = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final before = _list;
    _list = Scrollable.maybeOf(context);
    if (before == null && _list != null) _lookAfterFrame();
    _update();
  }

  @override
  void didUpdateWidget(Loop old) {
    super.didUpdateWidget(old);
    _loop.duration = widget.period;
    _update();
  }

  /// Looks after every frame that is drawn anyway: a part also comes into sight when something above it closes, not only by
  /// scrolling. This asks for no frame of its own.
  void _lookAfterFrame() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || _list == null) return;
    _look();
    _lookAfterFrame();
  });

  /// Whether any of the part is inside the list it scrolls in.
  void _look() {
    final box = context.findRenderObject();
    final view = _list?.notificationContext?.findRenderObject();
    if (box is! RenderBox || view is! RenderBox || !box.attached || !box.hasSize || !view.hasSize) return;
    final place = box.localToGlobal(Offset.zero, ancestor: view) & box.size;
    final seen = place.overlaps(Offset.zero & view.size);
    if (seen == _seen) return;
    _seen = seen;
    _update();
  }

  void _update() {
    final run = widget.running && _seen && !context.stillMotion;
    if (context.stillMotion) _loop.value = widget.rest;
    if (run == _runs) return;
    _runs = run;
    if (run) {
      _loop.repeat(reverse: widget.back);
    } else if (widget.running || !_seen || context.stillMotion) {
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

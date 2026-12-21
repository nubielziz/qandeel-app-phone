import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';

/// Plays one motion of [child] each time [signal] changes to another value that is not null.
///
/// The first value plays nothing: what was already so when the screen opened is no news.
class _Once extends StatefulWidget {
  const _Once({required this.signal, required this.duration, required this.move, required this.child});

  final Object? signal;
  final Duration duration;
  final Widget Function(double t, Widget child) move;
  final Widget child;

  @override
  State<_Once> createState() => _OnceState();
}

class _OnceState extends State<_Once> with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(vsync: this, duration: widget.duration, value: 1);

  @override
  void didUpdateWidget(_Once old) {
    super.didUpdateWidget(old);
    if (widget.signal != null && widget.signal != old.signal && !context.stillMotion) _motion.forward(from: 0);
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _motion,
    builder: (context, child) => widget.move(_motion.value, child!),
    child: widget.child,
  );
}

/// Moves a wrong field 6 dp aside and back, once for every new [signal].
class Shake extends StatelessWidget {
  const Shake({required this.signal, required this.child, super.key});

  final Object? signal;
  final Widget child;

  @override
  Widget build(BuildContext context) => _Once(
    signal: signal,
    duration: Motion.shake,
    move: (t, child) => Transform.translate(
      offset: Offset(Motion.shakeBy * math.sin(t * 3 * math.pi) * (1 - t) * 1.2, 0),
      child: child,
    ),
    child: child,
  );
}

/// Swings the bell once from its top, for every new [signal].
class Swing extends StatelessWidget {
  const Swing({required this.signal, required this.child, super.key});

  final Object? signal;
  final Widget child;

  @override
  Widget build(BuildContext context) => _Once(
    signal: signal,
    duration: Motion.swing,
    move: (t, child) => Transform.rotate(
      angle: 0.32 * math.sin(t * 4 * math.pi) * (1 - t),
      alignment: Alignment.topCenter,
      child: child,
    ),
    child: child,
  );
}

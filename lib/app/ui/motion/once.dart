import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';

/// Plays one motion of [child] each time [signal] changes to another value that is not null.
///
/// The first value plays nothing: what was already so when the screen opened is no news.
class _Once extends StatefulWidget {
  const _Once({required this.signal, required this.duration, required this.move, required this.child, this.onNews});

  final Object? signal;
  final Duration duration;
  final Widget Function(double t, Widget child) move;
  final Widget child;

  /// Runs with every new signal, also when nothing moves because animations are off.
  final VoidCallback? onNews;

  @override
  State<_Once> createState() => _OnceState();
}

class _OnceState extends State<_Once> with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(vsync: this, duration: widget.duration, value: 1);

  @override
  void didUpdateWidget(_Once old) {
    super.didUpdateWidget(old);
    if (widget.signal == null || widget.signal == old.signal) return;
    // A number that went down is no news.
    if ((old.signal, widget.signal) case (final num before, final num now) when now <= before) return;
    widget.onNews?.call();
    // One that comes in the middle lets the motion finish, instead of jumping back to its start.
    if (!context.stillMotion && !_motion.isAnimating) _motion.forward(from: 0);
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

/// Swings [times] from side to side, less and less: 1 at its first turn, 0 at both ends.
double _away(double t, double times) => math.sin(t * 2 * times * math.pi) * (1 - t) / (1 - 1 / (4 * times));

/// Moves a wrong field 6 dp aside and back, once for every new [signal], with the touch of a refusal.
class Shake extends StatelessWidget {
  const Shake({required this.signal, required this.child, super.key});

  final Object? signal;
  final Widget child;

  @override
  Widget build(BuildContext context) => _Once(
    signal: signal,
    onNews: Haptics.refusal,
    duration: Motion.shake,
    move: (t, child) => Transform.translate(offset: Offset(Motion.shakeBy * _away(t, 1.5), 0), child: child),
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
    move: (t, child) =>
        Transform.rotate(angle: Motion.swingBy * _away(t, 1.5), alignment: Alignment.topCenter, child: child),
    child: child,
  );
}

/// Lets a mark grow and fall back once for every new [signal], such as a number that went up.
class Pop extends StatelessWidget {
  const Pop({required this.signal, required this.child, super.key});

  final Object? signal;
  final Widget child;

  @override
  Widget build(BuildContext context) => _Once(
    signal: signal,
    duration: Motion.pop,
    // Up fast and down slowly: 1 at a third of the way, 0 at both ends.
    move: (t, child) =>
        Transform.scale(scale: 1 + Motion.popBy * math.sin(t * math.pi) * (1 - t) / 0.579, child: child),
    child: child,
  );
}

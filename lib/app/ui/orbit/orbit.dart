import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/loop.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/orbit/orbit_shape.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';

/// The ring of the logo around [child], painted from a value that may change on every frame.
///
/// Nothing is built or laid out while the ring moves: its layers only paint again. The parts that know when to move it are
/// `OrderOrbit`, `OrbitSpinner` and the pull to refresh.
class Orbit extends StatelessWidget {
  const Orbit({
    required this.size,
    required this.value,
    super.key,
    this.shape,
    this.child,
    this.track = AppColors.stageTrack,
    this.color = AppColors.gold,
    this.waits = true,
  });

  final Size size;
  final ValueListenable<OrbitValue> value;

  /// Where the ring lies; by default it fills a square box.
  final OrbitShape? shape;
  final Widget? child;

  /// The line the ball follows, or null for none.
  final Color? track;
  final Color color;

  /// Whether the light around the ball breathes: something is still on its way.
  final bool waits;

  @override
  Widget build(BuildContext context) {
    final ring = shape ?? OrbitShape.box(size.width);
    final glow = context.colors.orbitGlow;
    Widget band(OrbitHalf half) => RepaintBoundary(
      child: CustomPaint(
        size: size,
        painter: _BandPainter(value, ring, half, color: color, track: track, glow: glow),
      ),
    );
    Widget ball(OrbitHalf half) => Loop(
      period: Motion.halo,
      running: waits,
      builder: (context, halo) => RepaintBoundary(
        child: CustomPaint(
          size: size,
          painter: _BallPainter(value, halo, ring, half, color: color),
        ),
      ),
    );
    return SizedBox.fromSize(
      size: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // A painted box would take the taps meant for what lies beside the ring.
          IgnorePointer(child: band(OrbitHalf.behind)),
          IgnorePointer(child: ball(OrbitHalf.behind)),
          ?child,
          IgnorePointer(child: band(OrbitHalf.front)),
          IgnorePointer(child: ball(OrbitHalf.front)),
        ],
      ),
    );
  }
}

class _BandPainter extends CustomPainter {
  _BandPainter(this.value, this.shape, this.half, {required this.color, required this.track, required this.glow})
    : super(repaint: value);

  final ValueListenable<OrbitValue> value;
  final OrbitShape shape;
  final OrbitHalf half;
  final Color color;
  final Color? track;
  final Color glow;

  @override
  void paint(Canvas canvas, Size size) {
    final now = value.value;
    final gold = Color.lerp(color, AppColors.spent, now.spent)!;
    final shine = Color.lerp(glow, color.withValues(alpha: 0.9), now.light)!;
    final alpha = shine.a * (1 - now.spent);

    if (half == OrbitHalf.behind && alpha > 0 && now.travelled >= 0) {
      final light = Paint()
        ..color = shine.withValues(alpha: alpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, shape.glowBlur * (1 + 0.5 * now.light));
      final grow = 2 + 1.5 * now.light;
      canvas
        ..drawPath(shape.band(now, OrbitHalf.behind, grow: grow), light)
        ..drawPath(shape.band(now, OrbitHalf.front, grow: grow), light)
        ..drawCircle(shape.at(now.travelled, turn: now.turn), 1.7 * shape.ballRadius(now.travelled), light);
    }
    if (track case final track?) {
      canvas.drawPath(
        shape.track(half),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = track,
      );
    }
    final band = shape.band(now, half);
    if (half == OrbitHalf.front && alpha > 0 && now.travelled >= 0) {
      canvas.drawPath(
        band,
        Paint()
          ..color = shine.withValues(alpha: alpha)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, shape.edgeBlur),
      );
    }
    canvas.drawPath(band, Paint()..color = gold);
  }

  @override
  bool shouldRepaint(_BandPainter old) =>
      old.value != value ||
      old.shape != shape ||
      old.half != half ||
      old.color != color ||
      old.track != track ||
      old.glow != glow;
}

/// The ball and the light around it, on the half where the ball is now.
class _BallPainter extends CustomPainter {
  _BallPainter(this.value, this.halo, this.shape, this.half, {required this.color})
    : super(repaint: Listenable.merge([value, halo]));

  static const _haloLow = 0.2;
  static const _haloHigh = 0.42;
  static const _haloSize = 2.1;

  final ValueListenable<OrbitValue> value;
  final Animation<double> halo;
  final OrbitShape shape;
  final OrbitHalf half;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final now = value.value;
    if (now.travelled < 0) return;
    final radius = shape.ballRadius(now.travelled);
    if (radius <= 0 || shape.halfAt(now.travelled, turn: now.turn) != half) return;
    final place = shape.at(now.travelled, turn: now.turn);
    // Half a loop up, half a loop down.
    final wave = Motion.loopCurve.transform(1 - (2 * halo.value - 1).abs());
    final gold = Color.lerp(color, AppColors.spent, now.spent)!;
    canvas
      ..drawCircle(
        place,
        _haloSize * radius,
        Paint()..color = gold.withValues(alpha: _haloLow + (_haloHigh - _haloLow) * wave),
      )
      ..drawCircle(place, radius, Paint()..color = gold);
  }

  @override
  bool shouldRepaint(_BallPainter old) =>
      old.value != value || old.halo != halo || old.shape != shape || old.half != half || old.color != color;
}

/// A small ring whose ball keeps orbiting: something is on its way.
class OrbitSpinner extends StatelessWidget {
  const OrbitSpinner({super.key, this.size = 30, this.color = AppColors.gold, this.track});

  /// How long the band behind the ball is.
  static const tail = 230.0;

  final double size;
  final Color color;
  final Color? track;

  @override
  Widget build(BuildContext context) => Loop(
    period: Motion.orbit,
    builder: (context, loop) =>
        Orbit(size: Size.square(size), value: _Orbiting(loop), color: color, track: track, waits: false),
  );
}

/// Turns a loop from 0 to 1 into a ball that goes around once.
class _Orbiting extends Animation<OrbitValue> with AnimationWithParentMixin<double> {
  _Orbiting(this.parent);

  @override
  final Animation<double> parent;

  @override
  OrbitValue get value => OrbitValue(OrbitSpinner.tail, turn: -360 * parent.value);
}

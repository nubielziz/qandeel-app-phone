import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

/// What the ring shows at one moment. Angles are in degrees.
@immutable
final class OrbitValue {
  const OrbitValue(this.travelled, {this.turn = 0, this.spent = 0, this.light = 0});

  /// The ball comes around from behind the picture and stands at [rest] when [way] is 1. Its band grows with its speed and is gone
  /// when it slows down.
  factory OrbitValue.coming(double way, {required double rest}) {
    final band = 4 * _comingBand * way * (1 - way);
    return OrbitValue(rest + band, turn: band + _comingFrom * (1 - way));
  }

  static const _comingFrom = 230.0;
  static const _comingBand = 110.0;

  /// No band and no ball: only the line the ball will follow.
  static const empty = OrbitValue(-1);

  /// How far the ball has gone from the start; 360 is a closed ring without a ball.
  final double travelled;

  /// Moves the start itself along the ring, for a ball that keeps orbiting.
  final double turn;

  /// From gold (0) to the grey of a refused order (1).
  final double spent;

  /// The swell of light when an order is completed, 0 to 1.
  final double light;

  @override
  bool operator ==(Object other) =>
      other is OrbitValue &&
      other.travelled == travelled &&
      other.turn == turn &&
      other.spent == spent &&
      other.light == light;

  @override
  int get hashCode => Object.hash(travelled, turn, spent, light);
}

/// The two halves of the ring: the picture stands between them.
enum OrbitHalf { behind, front }

/// The geometry of the ring of the logo: a flat, tilted ellipse and a band on it that is thin at its start, like one stroke of
/// a brush.
@immutable
final class OrbitShape {
  const OrbitShape({required this.centre, required this.radius, this.tilt = -28, this.thickness = 1, this.ball = 1});

  /// The ring of a square box: it takes 94% of the width.
  OrbitShape.box(double side, {double ball = 1})
    : this(centre: Offset(side / 2, side / 2), radius: side * _spread, ball: ball);

  static const _spread = 0.47;
  static const _flat = 0.4;
  static const _start = 215.0;
  static const _smallestBall = 3.6;

  /// Degrees between two points of the outline: less than a tenth of a pixel off the true curve.
  static const _detail = 3.0;

  /// How far the half behind reaches under the front one: two smoothed edges side by side would leave a thin line between them.
  static const _lap = 2.0;

  final Offset centre;
  final double radius;
  final double tilt;

  /// The band against the design's own, for a picture that needs a finer one.
  final double thickness;

  /// The ball against the design's own.
  final double ball;

  /// The box the measures refer to.
  double get _side => radius / _spread;

  double get glowBlur => _side * 0.055 * thickness;
  double get edgeBlur => _side * 0.02 * thickness;

  double ballRadius(double travelled) =>
      math.max(_smallestBall, 0.052 * _side * ball) * (1 - _smooth((travelled - 330) / 30));

  /// Where the ball is after [travelled] degrees.
  Offset at(double travelled, {double turn = 0}) => _place(_angle(travelled, turn), 0);

  /// Whether the ball is on the half that passes behind the picture.
  OrbitHalf halfAt(double travelled, {double turn = 0}) =>
      math.sin(_angle(travelled, turn)) < 0 ? OrbitHalf.behind : OrbitHalf.front;

  /// The width of the band [along] its way, when the whole band is [travelled] long.
  double bandWidth(double along, double travelled) {
    final length = math.max(travelled, 200);
    final brush = along < 0.28 * length
        ? lerpDouble(0.005, 0.036, _smooth(along / (0.28 * length)))!
        : along < 0.45 * length
        ? 0.036
        : lerpDouble(0.036, 0.0229, ((along - 0.45 * length) / (0.55 * length)).clamp(0, 1))!;
    // A closing ring loses the brush stroke and gets the same width all around.
    return lerpDouble(brush, 0.0252, _smooth((travelled - 265) / 95))! * _side * thickness;
  }

  /// The part of the band that lies on [half]. [grow] widens it, for the light around it.
  Path band(OrbitValue value, OrbitHalf half, {double grow = 1}) {
    final path = Path();
    if (value.travelled <= 0) return path;
    var from = 0.0;
    while (from < value.travelled) {
      // The band changes sides wherever the angle is a multiple of 180. A rest of nothing means it stands on one.
      final rest = (_start + value.turn - from) % 180;
      var to = from + (rest < 1e-6 ? 180 : rest);
      if (to > value.travelled) to = value.travelled;
      if (halfAt((from + to) / 2, turn: value.turn) == half) {
        final lap = half == OrbitHalf.behind ? _lap : 0.0;
        _piece(path, value, math.max(0, from - lap), math.min(value.travelled, to + lap), grow);
      }
      from = to;
    }
    return path;
  }

  /// The thin line the ball follows.
  Path track(OrbitHalf half) {
    final path = Path();
    final first = half == OrbitHalf.front ? 0.0 : math.pi;
    const points = 40;
    for (var i = 0; i <= points; i++) {
      final place = _place(first + math.pi * i / points, 0);
      i == 0 ? path.moveTo(place.dx, place.dy) : path.lineTo(place.dx, place.dy);
    }
    return path;
  }

  void _piece(Path path, OrbitValue value, double from, double to, double grow) {
    final steps = math.max(1, ((to - from) / _detail).ceil());
    final outline = List<Offset>.filled(2 * (steps + 1), Offset.zero);
    for (var i = 0; i <= steps; i++) {
      final along = from + (to - from) * i / steps;
      final angle = _angle(along, value.turn);
      final half = bandWidth(along, value.travelled) * grow / 2;
      outline[i] = _place(angle, half);
      outline[outline.length - 1 - i] = _place(angle, -half);
    }
    path.addPolygon(outline, true);
  }

  /// The ball leaves the start at the lower left and passes in front first.
  double _angle(double travelled, double turn) => (_start + turn - travelled) * math.pi / 180;

  /// A point of the ellipse, moved [out] along its normal.
  Offset _place(double angle, double out) {
    final (sine, cosine) = (math.sin(angle), math.cos(angle));
    final flat = radius * _flat;
    var (x, y) = (radius * cosine, flat * sine);
    if (out != 0) {
      final (nx, ny) = (flat * cosine, radius * sine);
      final length = math.sqrt(nx * nx + ny * ny);
      x += nx / length * out;
      y += ny / length * out;
    }
    final (ts, tc) = (math.sin(tilt * math.pi / 180), math.cos(tilt * math.pi / 180));
    return centre + Offset(x * tc - y * ts, x * ts + y * tc);
  }

  static double _smooth(double t) {
    final x = t.clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  @override
  bool operator ==(Object other) =>
      other is OrbitShape &&
      other.centre == centre &&
      other.radius == radius &&
      other.tilt == tilt &&
      other.thickness == thickness &&
      other.ball == ball;

  @override
  int get hashCode => Object.hash(centre, radius, tilt, thickness, ball);
}

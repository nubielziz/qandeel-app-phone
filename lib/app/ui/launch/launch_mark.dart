import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/svg_path.dart';
import 'package:imei_hub/app/ui/launch/mark_shapes.dart';

/// The mark of the logo as the system shows it at launch, with a ring that can draw itself again.
///
/// At 0 and at 1 it looks exactly like the picture of the splash screen (`res/drawable/launch_mark.xml`), so the hand-over shows no
/// jump. In between the ball goes around once and draws the ring behind it.
class LaunchMark extends StatelessWidget {
  const LaunchMark({required this.way, super.key});

  /// The width of the mark on the splash screen. Android gives the icon 288 dp and shows a circle of 192 of it.
  static const width = 148.0;

  final ValueListenable<double> way;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'IMEI-HUB',
    image: true,
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size(width, width * MarkShapes.box.height / MarkShapes.box.width),
        painter: _MarkPainter(way),
      ),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.way) : super(repaint: way);

  /// How much of the ring stays visible where the ball has not been yet.
  static const _rest = 0.18;

  /// The part of the way in which the old ring fades.
  static const _fade = 0.16;

  static final List<Path> _letters = [for (final shape in MarkShapes.letters) parseSvgPath(shape)];
  static final List<Path> _ring = [for (final shape in MarkShapes.ring) parseSvgPath(shape)];
  static final ui.PathMetric _way = parseSvgPath(MarkShapes.way).computeMetrics().first;
  static final Paint _gold = Paint()
    ..shader = ui.Gradient.linear(
      const Offset(MarkShapes.ringFrom, 0),
      const Offset(MarkShapes.ringTo, 0),
      MarkShapes.ringColors,
      MarkShapes.ringStops,
    );

  final ValueListenable<double> way;

  @override
  void paint(Canvas canvas, Size size) {
    const box = MarkShapes.box;
    canvas
      ..scale(size.width / box.width)
      ..translate(-box.left, -box.top);
    final white = Paint()..color = const Color(0xffffffff);
    for (final letter in _letters) {
      canvas.drawPath(letter, white);
    }
    final gone = way.value;
    var ball = MarkShapes.ballPlace;
    if (gone <= 0 || gone >= 1) {
      _drawRing(canvas, _gold);
    } else {
      final rest = 1 - (1 - _rest) * (gone / _fade).clamp(0, 1);
      final layer = box.inflate(40);
      canvas.saveLayer(layer, Paint()..color = Color.fromRGBO(0, 0, 0, rest));
      _drawRing(canvas, _gold);
      canvas
        ..restore()
        ..saveLayer(layer, Paint())
        // The middle line of the ring, drawn wide, is the window through which the new ring shows.
        ..drawPath(
          _way.extractPath(0, _way.length * gone),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 64
            ..color = const Color(0xffffffff),
        )
        ..saveLayer(layer, Paint()..blendMode = BlendMode.srcIn);
      _drawRing(canvas, _gold);
      canvas
        ..restore()
        ..restore();
      ball = _way.getTangentForOffset(_way.length * gone)!.position;
    }
    canvas.drawCircle(ball, MarkShapes.ballRadius, Paint()..color = MarkShapes.ball);
  }

  void _drawRing(Canvas canvas, Paint paint) {
    for (final part in _ring) {
      canvas.drawPath(part, paint);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.way != way;
}

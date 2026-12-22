import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';

/// The sound of a spoken order, as bars. They turn gold from the left as far as [way] has gone, like a voice note that is heard.
class VoiceWave extends StatelessWidget {
  const VoiceWave(this.way, {super.key});

  final Animation<double> way;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(painter: _WavePainter(way), size: const Size(double.infinity, 26)),
  );
}

class _WavePainter extends CustomPainter {
  const _WavePainter(this.way) : super(repaint: way);

  static const _bar = 3.0;
  static const _step = 6.0;

  /// How far around the place that is heard now the bars stand higher.
  static const _near = 30.0;

  final Animation<double> way;

  /// How high a bar is at rest, from 0 to 1: loud and quiet by turns, as speech is.
  static double _loudness(int bar) => 0.22 + 0.6 * (math.sin(bar * 0.83) * math.sin(bar * 0.31 + 0.9)).abs();

  @override
  void paint(Canvas canvas, Size size) {
    final count = ((size.width + _step - _bar) / _step).floor();
    // It begins before the first bar and ends behind the last one.
    final heard = way.value * (size.width + 2 * _near) - _near;
    final paint = Paint();
    for (var bar = 0; bar < count; bar++) {
      final x = bar * _step + _bar / 2;
      final near = 1 - ((x - heard).abs() / _near).clamp(0.0, 1.0);
      final height = math.min(1, _loudness(bar) * (1 + 0.55 * near)) * size.height;
      paint.color = Color.lerp(AppColors.stageTrack, AppColors.gold, ((heard - x) / _step).clamp(0.0, 1.0))!;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, size.height / 2), width: _bar, height: height),
          const Radius.circular(_bar / 2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.way != way;
}

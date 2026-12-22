import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/icons/svg_path.dart';

/// A Lucide icon in the colour of the text around it.
///
/// It is painted from Lucide's own shapes and not from its font, because the design uses several stroke widths and some icons
/// draw themselves ([progress]).
class AppIcon extends StatelessWidget {
  const AppIcon(this.icon, {super.key, this.size = 24, this.stroke = 2, this.color, this.progress, this.label});

  final LucideIcon icon;
  final double size;

  /// The width of the stroke on Lucide's grid of 24.
  final double stroke;
  final Color? color;

  /// How much of the icon is drawn, from 0 to 1; null for all of it.
  final Animation<double>? progress;

  /// What a screen reader says; null when a text beside it says the same.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final painted = CustomPaint(
      size: Size.square(size),
      painter: _LucidePainter(
        icon,
        stroke: stroke,
        color: color ?? DefaultTextStyle.of(context).style.color ?? const Color(0xff000000),
        progress: progress,
      ),
    );
    return label == null ? painted : Semantics(label: label, image: true, child: painted);
  }
}

class _LucidePainter extends CustomPainter {
  _LucidePainter(this.icon, {required this.stroke, required this.color, this.progress}) : super(repaint: progress);

  static final Map<LucideIcon, List<Path>> _parsed = {};

  final LucideIcon icon;
  final double stroke;
  final Color color;
  final Animation<double>? progress;

  @override
  void paint(Canvas canvas, Size size) {
    final drawn = progress?.value ?? 1;
    if (drawn <= 0) return;
    canvas.scale(size.width / 24);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    for (final path in _parsed.putIfAbsent(icon, () => [for (final data in icon.paths) parseSvgPath(data)])) {
      if (drawn >= 1) {
        canvas.drawPath(path, paint);
      } else {
        for (final metric in path.computeMetrics()) {
          canvas.drawPath(metric.extractPath(0, metric.length * drawn), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_LucidePainter old) =>
      old.icon != icon || old.stroke != stroke || old.color != color || old.progress != progress;
}

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';

/// The square behind the logo of a service. In the dark theme it is not plain white: the ring's gold lights its corner.
class Plate extends StatelessWidget {
  const Plate({
    required this.size,
    required this.child,
    super.key,
    this.fills = false,
    this.lit = false,
    this.line = false,
  });

  /// The plate in the middle of a ring of this width.
  Plate.inRing(double ring, {required this.child, super.key, this.fills = false})
    : size = sizeIn(ring),
      lit = true,
      line = false;

  /// The rings of the design and their plates: the plate takes less of a wide ring than of a small one.
  static const _inRings = [(84.0, 38.0), (98.0, 46.0), (138.0, 66.0), (164.0, 72.0), (214.0, 88.0), (300.0, 116.0)];

  /// How wide the plate in a ring of this width is.
  static double sizeIn(double ring) {
    final next = _inRings.indexWhere((known) => ring <= known.$1);
    if (next < 1) {
      final (width, plate) = next == 0 ? _inRings.first : _inRings.last;
      return ring * plate / width;
    }
    final ((below, small), (above, large)) = (_inRings[next - 1], _inRings[next]);
    return small + (large - small) * (ring - below) / (above - below);
  }

  final double size;
  final Widget child;

  /// Whether [child] is a picture that fills the plate; a logo keeps a margin.
  final bool fills;
  final bool lit;

  /// A thin outline, for a plate on a card of the same colour.
  final bool line;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final corners = BorderRadius.circular(size * 0.29);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colors.plate,
        gradient: lit
            ? RadialGradient(
                center: const Alignment(0.68, 1.16),
                radius: 1.18,
                colors: [colors.plateGlow, colors.plate, colors.plateMid, colors.plateDeep],
                stops: const [0, 0.3, 0.64, 1],
              )
            : null,
        borderRadius: corners,
        boxShadow: line ? [BoxShadow(color: colors.line, spreadRadius: 1)] : null,
      ),
      child: ClipRRect(
        borderRadius: corners,
        child: Padding(padding: EdgeInsets.all(fills ? 0 : size * 0.14), child: child),
      ),
    );
  }
}

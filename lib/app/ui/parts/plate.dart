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
  const Plate.inRing(double ring, {required this.child, super.key, this.fills = false})
    : size = ring * 0.44,
      lit = true,
      line = false;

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

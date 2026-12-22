import 'dart:ui' show Gradient;

import 'package:flutter/widgets.dart' hide Gradient;
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// A white card on the page; in the dark theme a grey one with a thin light on its top edge.
class Surface extends StatelessWidget {
  const Surface({
    required this.child,
    super.key,
    this.padding = EdgeInsets.zero,
    this.radius = 20,
    this.clips = false,
    this.color,
    this.shadow,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  /// For a card whose picture or pressed row reaches its corners.
  final bool clips;
  final Color? color;
  final List<BoxShadow>? shadow;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final corners = BorderRadius.circular(radius);
    final content = Padding(padding: padding, child: child);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? colors.surface,
        borderRadius: corners,
        boxShadow: shadow ?? colors.cardShadow,
      ),
      child: CustomPaint(
        foregroundPainter: TopLight(corners, colors.sheen),
        child: clips ? ClipRRect(borderRadius: corners, child: content) : content,
      ),
    );
  }
}

/// One pixel of light along the top edge, as on glass.
class TopLight extends CustomPainter {
  const TopLight(this.corners, this.color);

  final BorderRadius corners;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (color.a == 0) return;
    final outline = corners.toRRect(Offset.zero & size);
    canvas
      ..save()
      ..clipRRect(outline)
      ..drawPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRRect(outline),
          Path()..addRRect(outline.shift(const Offset(0, 1))),
        ),
        Paint()..color = color,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(TopLight old) => old.corners != corners || old.color != color;
}

/// The dark area that carries the ring, the balance and the state of an order, in both themes.
///
/// In the light theme two soft lights lie in its corners; in the dark one a blue light rises from its lower edge.
class Stage extends StatelessWidget {
  const Stage({
    required this.child,
    super.key,
    this.padding = EdgeInsets.zero,
    this.radius = BorderRadius.zero,
    this.glowHeight = 150,
    this.glowStrength = 0.34,
    this.edge = true,
    this.ringLight,
  });

  /// The head of a page: it reaches under the status bar and has round lower corners.
  static const headCorners = BorderRadius.vertical(bottom: Radius.circular(30));

  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius radius;

  /// How high and how strong the blue light of the dark theme is.
  final double glowHeight;
  final double glowStrength;

  /// Whether the lower edge shines in the dark theme; not where the stage fills the screen.
  final bool edge;

  /// The gold light a ring throws on the stage in the dark theme.
  final RingLight? ringLight;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: radius,
    // The signs of the system bars are light as long as a stage lies under them.
    child: AnnotatedRegion(
      value: systemBars(context, overDark: true, ground: context.colors.stage),
      child: CustomPaint(
        painter: _StagePainter(context.colors, glowHeight, glowStrength, edge: edge, ringLight: ringLight),
        child: DefaultTextStyle.merge(
          style: AppType.body.copyWith(color: AppColors.onStage),
          child: Padding(padding: padding, child: child),
        ),
      ),
    ),
  );

  /// The light in the upper right corner in the light theme: its size for the size of the stage, and where it ends.
  static const _lightAcross = 0.85;
  static const _lightDown = 0.9;
  static const _lightEnd = 0.62;
}

/// Goes on over the upper edge of a [Stage] with what that edge shows, so that none is seen between the two.
class StageAbove extends StatelessWidget {
  const StageAbove({super.key});

  @override
  Widget build(BuildContext context) {
    final AppColors(:stage, :stageLight) = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [stage, Color.alphaBlend(stageLight, stage)],
          stops: const [1 - Stage._lightAcross * Stage._lightEnd, 1],
        ),
      ),
      child: const SizedBox.expand(),
    );
  }
}

/// Where the light of a ring lies on its stage, and how strong it is.
@immutable
final class RingLight {
  const RingLight({required this.centre, required this.radius, this.strength = 0.16});

  final Offset centre;
  final double radius;
  final double strength;

  @override
  bool operator ==(Object other) =>
      other is RingLight && other.centre == centre && other.radius == radius && other.strength == strength;

  @override
  int get hashCode => Object.hash(centre, radius, strength);
}

class _StagePainter extends CustomPainter {
  const _StagePainter(this.colors, this.glowHeight, this.glowStrength, {required this.edge, this.ringLight});

  final AppColors colors;
  final double glowHeight;
  final double glowStrength;
  final bool edge;
  final RingLight? ringLight;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas.drawRect(area, Paint()..color = colors.stage);

    void light(Offset centre, double across, double down, List<Color> shades, List<double> stops) {
      final place = Matrix4.identity()
        ..translateByDouble(centre.dx, centre.dy, 0, 1)
        ..scaleByDouble(across, down, 1, 1);
      canvas.drawRect(
        area,
        Paint()..shader = Gradient.radial(Offset.zero, 1, shades, stops, TileMode.clamp, place.storage),
      );
    }

    // How dark the theme is, so that both looks fade into each other while the theme changes.
    final night = colors.stageEdge.a / AppColors.dark.stageEdge.a;
    if (night < 1) {
      final blue = AppColors.light.stageAccent;
      light(
        Offset(0, size.height),
        0.7 * size.width,
        0.6 * size.height,
        [blue.withValues(alpha: 0.26 * (1 - night)), blue.withValues(alpha: 0)],
        const [0, 1],
      );
      light(
        Offset(size.width, 0),
        Stage._lightAcross * size.width,
        Stage._lightDown * size.height,
        [colors.stageLight, colors.stageLight.withValues(alpha: 0)],
        const [0, Stage._lightEnd],
      );
    }
    if (night > 0) {
      List<Color> fade(Color color, double strength, List<double> steps) => [
        for (final step in steps) color.withValues(alpha: strength * step * night),
      ];
      light(
        Offset(size.width / 2, size.height),
        0.92 * size.width,
        glowHeight,
        fade(AppColors.dark.stageAccent, glowStrength, const [1, 0.58, 0.2, 0]),
        const [0, 0.32, 0.66, 1],
      );
      if (ringLight case final ring?) {
        light(
          ring.centre,
          ring.radius,
          ring.radius,
          fade(AppColors.gold, ring.strength, const [1, 0.62, 0.26, 0.07, 0]),
          const [0, 0.25, 0.52, 0.78, 1],
        );
      }
      if (edge) {
        final line = Rect.fromLTWH(0, size.height - 1, size.width, 1);
        canvas.drawRect(
          line,
          Paint()
            ..shader = Gradient.linear(
              line.centerLeft,
              line.centerRight,
              [colors.stageEdge.withValues(alpha: 0), colors.stageEdge, colors.stageEdge.withValues(alpha: 0)],
              const [0.05, 0.5, 0.95],
            ),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_StagePainter old) =>
      old.colors != colors ||
      old.glowHeight != glowHeight ||
      old.glowStrength != glowStrength ||
      old.edge != edge ||
      old.ringLight != ringLight;
}

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/drawn_icon.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// The meaning of a colour, for badges, icons and amounts.
enum Tone {
  quiet,
  accent,
  success,
  warning,
  danger;

  /// The soft ground and the ink on it.
  (Color, Color) of(AppColors colors) => switch (this) {
    quiet => (colors.sunken, colors.inkSoft),
    accent => (colors.accentSoft, colors.accentInk),
    success => (colors.successSoft, colors.success),
    warning => (colors.warningSoft, colors.warning),
    danger => (colors.dangerSoft, colors.danger),
  };
}

/// A small rounded word that says a state. The icon says it too, so the colour never stands alone.
class StateBadge extends StatelessWidget {
  const StateBadge(this.label, {super.key, this.tone = Tone.quiet, this.icon});

  const StateBadge.pending({super.key}) : label = 'Pending', tone = Tone.quiet, icon = LucideIcons.clock;
  const StateBadge.processing({super.key}) : label = 'Processing', tone = Tone.warning, icon = LucideIcons.circleDashed;
  const StateBadge.completed({super.key}) : label = 'Completed', tone = Tone.success, icon = LucideIcons.circleCheck;
  const StateBadge.rejected({super.key}) : label = 'Rejected', tone = Tone.danger, icon = LucideIcons.circleX;

  final String label;
  final Tone tone;
  final LucideIcon? icon;

  @override
  Widget build(BuildContext context) {
    final (ground, ink) = tone.of(context.colors);
    return Container(
      constraints: const BoxConstraints(minHeight: 24),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: ground, borderRadius: BorderRadius.circular(12)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon case final icon?) ...[AppIcon(icon, size: 13, stroke: 2.4, color: ink), const SizedBox(width: 5)],
          Flexible(
            child: Text(label, style: AppType.captionStrong.copyWith(color: ink)),
          ),
        ],
      ),
    );
  }
}

/// A number on the corner of an icon. It does not grow with the text size: it has no room, and a label says the number.
class CountBadge extends StatelessWidget {
  const CountBadge(
    this.count, {
    super.key,
    this.ground = AppColors.badge,
    this.ink = AppColors.onBadge,
    this.size = 18,
  });

  final int count;
  final Color ground;
  final Color ink;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    height: size,
    constraints: BoxConstraints(minWidth: size),
    padding: const EdgeInsets.symmetric(horizontal: 4),
    decoration: BoxDecoration(color: ground, borderRadius: BorderRadius.circular(size / 2)),
    child: Center(
      widthFactor: 1,
      child: Text(
        count > 99 ? '99+' : '$count',
        textScaler: TextScaler.noScaling,
        style: AppType.tiny.copyWith(
          color: ink,
          fontSize: size > 16 ? 11 : 10,
          height: 1,
          fontWeight: size > 16 ? FontWeight.w700 : FontWeight.w800,
        ),
      ),
    ),
  );
}

/// An icon on a soft circle or tile, before the text of a row.
class IconTile extends StatelessWidget {
  const IconTile(
    this.icon, {
    super.key,
    this.tone,
    this.size = 36,
    this.iconSize = 19,
    this.round = true,
    this.drawn = false,
  });

  final LucideIcon icon;

  /// Null for the grey of plain rows, whose icon has the colour of the text.
  final Tone? tone;
  final double size;
  final double iconSize;
  final bool round;

  /// Whether the icon is news that draws itself.
  final bool drawn;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (ground, ink) = tone?.of(colors) ?? (colors.sunken, colors.ink);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: ground, borderRadius: BorderRadius.circular(round ? size / 2 : size * 0.3)),
      child: drawn ? DrawnIcon(icon, size: iconSize, color: ink) : AppIcon(icon, size: iconSize, color: ink),
    );
  }
}

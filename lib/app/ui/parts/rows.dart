import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// Rows that belong together, on one card with a line between them.
class RowGroup extends StatelessWidget {
  const RowGroup({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final line = ColoredBox(
      color: context.colors.line,
      child: const SizedBox(height: 1, width: double.infinity),
    );
    return Surface(
      clips: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, child) in children.indexed) ...[if (index > 0) line, child],
        ],
      ),
    );
  }
}

/// A row that leads somewhere: an icon, a title with a note, and something short at its end.
class LinkRow extends StatelessWidget {
  const LinkRow({
    required this.title,
    required this.onTap,
    super.key,
    this.icon,
    this.leading,
    this.note,
    this.end,
    this.endText,
  });

  final LucideIcon? icon;

  /// A picture in place of the icon.
  final Widget? leading;
  final String title;
  final String? note;
  final VoidCallback? onTap;
  final Widget? end;
  final String? endText;

  static const _padding = EdgeInsets.fromLTRB(14, 8, 16, 8);

  /// The height of a row with one line of title and one of note, for the grey shape that keeps its place.
  static double heightWithNote(BuildContext context) =>
      math.max(62, _padding.vertical + context.lineOf(AppType.bodyStrong) + context.lineOf(AppType.small));

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final large = context.largeText;
    final end = endText == null ? null : Text(endText!, style: AppType.small.tabular.copyWith(color: colors.inkFaint));
    return Pressable(
      onTap: onTap,
      row: true,
      radius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: note == null ? 56 : 62),
        child: Padding(
          padding: _padding,
          child: Row(
            children: [
              if (leading ?? (icon == null ? null : IconTile(icon!, iconSize: 18)) case final leading?) ...[
                leading,
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: AppType.bodyStrong),
                    if (note case final note?) Text(note, style: AppType.small.copyWith(color: colors.inkFaint)),
                    // Beside a large text it would leave no room for the title.
                    if (large) ?end,
                  ],
                ),
              ),
              if (end != null && !large) ...[const SizedBox(width: 12), end],
              if (this.end case final end?) ...[const SizedBox(width: 12), end],
            ],
          ),
        ),
      ),
    );
  }
}

/// A name and its value, as in the result of an order.
class ValueRow extends StatelessWidget {
  const ValueRow(this.name, this.value, {super.key, this.tone, this.icon});

  final String name;
  final String value;
  final Tone? tone;
  final LucideIcon? icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ink = tone?.of(colors).$2 ?? colors.ink;
    return MergeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 43),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: LayoutBuilder(
            builder: (context, room) => Row(
              children: [
                Expanded(
                  child: Text(name, style: AppType.body.copyWith(color: colors.inkSoft)),
                ),
                const SizedBox(width: 16),
                // A short value leaves its room to the name, a long one leaves the name a third.
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: room.maxWidth * 0.62),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon case final icon?) ...[
                        AppIcon(icon, size: 16, stroke: 2.2, color: ink),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          value,
                          textAlign: TextAlign.end,
                          style: AppType.bodyStrong.tabular.copyWith(color: ink),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The title of a part of a page, with a link to all of it.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.end, this.quiet = false});

  final String title;
  final Widget? end;

  /// The small grey title above a group of settings.
  final bool quiet;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 44),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: quiet ? AppType.smallStrong.copyWith(color: context.colors.inkFaint) : AppType.subheading,
            ),
          ),
        ),
        ?end,
      ],
    ),
  );
}

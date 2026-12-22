import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// Rows that belong together, on one card with a line between them.
class RowGroup extends StatelessWidget {
  const RowGroup({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Surface(
    clips: true,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (index, child) in children.indexed)
          // The line lies on the row and takes no height of its own.
          DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              border: index == children.length - 1 ? null : Border(bottom: BorderSide(color: context.colors.line)),
            ),
            child: child,
          ),
      ],
    ),
  );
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
    final end = endText == null ? null : Text(endText!, style: AppType.small.tabular.copyWith(color: colors.inkSoft));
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

/// A name and its value, as in the result of an order. Large words stand under each other where they do not fit beside each
/// other, so none is broken.
class ValueRow extends StatelessWidget {
  const ValueRow(this.name, this.value, {super.key, this.tone, this.icon});

  final String name;
  final String value;
  final Tone? tone;
  final LucideIcon? icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final large = context.largeText;
    final ink = tone?.of(colors).$2 ?? colors.ink;
    final name = Text(this.name, style: AppType.body.copyWith(color: colors.inkSoft));
    final value = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon case final icon?) ...[AppIcon(icon, size: 16, stroke: 2.2, color: ink), const SizedBox(width: 6)],
        Flexible(
          child: Text(
            this.value,
            textAlign: large ? TextAlign.start : TextAlign.end,
            style: AppType.bodyStrong.tabular.copyWith(color: ink),
          ),
        ),
      ],
    );
    return MergeSemantics(
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 43),
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: large
            ? Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 16,
                children: [name, value],
              )
            : LayoutBuilder(
                builder: (context, room) => Row(
                  children: [
                    Expanded(child: name),
                    const SizedBox(width: 16),
                    // A short value leaves its room to the name, a long one leaves the name a third.
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: room.maxWidth * 0.62),
                      child: value,
                    ),
                  ],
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

  /// The small grey title above a group of settings or the rows of one day, with its room above and below.
  final bool quiet;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(minHeight: quiet ? 0 : 44),
    padding: quiet ? const EdgeInsets.fromLTRB(2, 22, 2, 9) : null,
    child: Row(
      children: [
        Expanded(
          child: Heading(
            Text(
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

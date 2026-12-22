import 'dart:math' as math;

import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/between.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/once.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/remark.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// The track and the knob of a switch. The row around it takes the tap, so the switch itself is only a picture.
class SwitchPicture extends StatelessWidget {
  const SwitchPicture({required this.on, super.key});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ExcludeSemantics(
      child: SpringBetween(
        target: on ? 1 : 0,
        builder: (context, place) {
          final t = place.clamp(0.0, 1.0);
          return Container(
            width: 52,
            height: 32,
            decoration: BoxDecoration(
              color: Color.lerp(colors.sunken, colors.primary, t),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Color.lerp(colors.control, colors.primary, t)!, width: 2),
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Transform.translate(
                // The knob grows from 16 to 24 while it slides from its left to its right place.
                offset: Offset(2 + 20 * place, 0),
                child: Transform.scale(
                  scale: (16 + 8 * t) / 24,
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: Color.lerp(colors.control, AppColors.onPrimary, t),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: _DrawnCheck(on: on, size: 15, stroke: 3, color: colors.primary),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The box of a checkbox; the row around it takes the tap.
class CheckPicture extends StatelessWidget {
  const CheckPicture({required this.on, super.key, this.missed = false});

  final bool on;

  /// Whether the person went on without ticking it.
  final bool missed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ExcludeSemantics(
      child: Between(
        on: on,
        duration: Motion.exit,
        builder: (context, t, _) => Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: t),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: Color.lerp(missed ? colors.danger : colors.control, colors.primary, t)!,
              width: 2,
            ),
          ),
          child: OverflowBox(
            maxWidth: 15,
            maxHeight: 15,
            child: _DrawnCheck(on: on, size: 15, stroke: 3.2, color: AppColors.onPrimary),
          ),
        ),
      ),
    );
  }
}

/// The circle of one choice among several.
class RadioPicture extends StatelessWidget {
  const RadioPicture({required this.on, super.key});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ExcludeSemantics(
      child: SpringBetween(
        target: on ? 1 : 0,
        builder: (context, place) {
          final t = place.clamp(0.0, 1.0);
          final chosen = colors.radio;
          return Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Color.lerp(colors.control, chosen, t)!, width: 2),
            ),
            child: Transform.scale(
              scale: place,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: chosen, shape: BoxShape.circle),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A check that draws itself when [on] becomes true, and leaves at once when it becomes false.
class _DrawnCheck extends StatefulWidget {
  const _DrawnCheck({required this.on, required this.size, required this.stroke, required this.color});

  final bool on;
  final double size;
  final double stroke;
  final Color color;

  @override
  State<_DrawnCheck> createState() => _DrawnCheckState();
}

class _DrawnCheckState extends State<_DrawnCheck> with SingleTickerProviderStateMixin {
  late final AnimationController _drawn = AnimationController(
    vsync: this,
    duration: Motion.tick,
    reverseDuration: Motion.touch,
    value: widget.on ? 1 : 0,
  );
  late final CurvedAnimation _stroke = CurvedAnimation(parent: _drawn, curve: Motion.changeCurve);

  @override
  void didUpdateWidget(_DrawnCheck old) {
    super.didUpdateWidget(old);
    if (old.on == widget.on) return;
    if (context.stillMotion) {
      _drawn.value = widget.on ? 1 : 0;
    } else {
      widget.on ? _drawn.forward() : _drawn.reverse();
    }
  }

  @override
  void dispose() {
    _stroke.dispose();
    _drawn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      AppIcon(LucideIcons.check, size: widget.size, stroke: widget.stroke, color: widget.color, progress: _stroke);
}

/// A row with an icon, a title and a switch.
class SwitchRow extends StatelessWidget {
  const SwitchRow({required this.title, required this.on, required this.onChanged, super.key, this.icon, this.note});

  final LucideIcon? icon;
  final String title;
  final String? note;
  final bool on;

  /// Null while the choice cannot be changed.
  final ValueChanged<bool>? onChanged;

  static const _least = 68.0;
  static const _padding = EdgeInsets.fromLTRB(14, 9, 16, 9);

  /// The height of a row with one line of title and one of note, for the grey shape that keeps its place.
  static double heightWithNote(BuildContext context) =>
      math.max(_least, _padding.vertical + context.lineOf(AppType.bodyStrong) + context.lineOf(AppType.small));

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    return Pressable(
      onTap: change == null ? null : () => change(!on),
      button: false,
      toggled: on,
      row: true,
      radius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: _least),
        child: _Dimmed(
          when: change == null,
          child: Padding(
            padding: _padding,
            child: Row(
              children: [
                if (icon case final icon?) ...[IconTile(icon), const SizedBox(width: 12)],
                Expanded(
                  child: _Words(title: title, note: note),
                ),
                const SizedBox(width: 12),
                SwitchPicture(on: on),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A checkbox with its sentence. When the person went on without it, both turn red and what is wrong stands under them.
class CheckRow extends StatelessWidget {
  const CheckRow({
    required this.sentence,
    required this.on,
    required this.onChanged,
    super.key,
    this.error,
    this.attempt = 0,
  });

  /// Its links are spans with a [TapGestureRecognizer]; a screen reader and a keyboard find them beside the checkbox.
  final InlineSpan sentence;
  final bool on;
  final ValueChanged<bool>? onChanged;
  final String? error;

  /// Counts the tries to send, as in a field.
  final int attempt;

  static const _padding = EdgeInsets.symmetric(horizontal: 16, vertical: 12);
  static const _beforeText = 36.0;

  /// A sentence with links. Only they are read again after the checkbox, and each is a widget that a keyboard reaches.
  static InlineSpan _drawn(InlineSpan span) => switch (span) {
    TextSpan(:final text?, :final style, recognizer: TapGestureRecognizer(:final onTap)) => WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: Pressable(
        onTap: onTap,
        button: false,
        link: true,
        radius: BorderRadius.circular(4),
        // It is scaled together with the sentence.
        child: Text(text, textScaler: TextScaler.noScaling, style: AppType.body.merge(style)),
      ),
    ),
    TextSpan(:final text, :final style, :final children) => TextSpan(
      text: text,
      semanticsLabel: text == null ? null : '',
      style: style,
      children: [...?children?.map(_drawn)],
    ),
    _ => span,
  };

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    var links = false;
    sentence.visitChildren((span) => !(links = links || (span is TextSpan && span.recognizer != null)));
    return Shake(
      signal: error == null ? null : (error, attempt),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Pressable(
            onTap: change == null ? null : () => change(!on),
            button: false,
            checked: on,
            // A sentence with links is read in pieces, so the checkbox says it whole.
            label: links ? sentence.toPlainText() : null,
            readsChild: links,
            row: true,
            radius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: _Dimmed(
                when: change == null,
                child: Padding(
                  padding: _padding,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(1),
                        child: CheckPicture(on: on, missed: error != null),
                      ),
                      const SizedBox(width: _beforeText - 24),
                      Expanded(
                        child: Text.rich(
                          links ? _drawn(sentence) : sentence,
                          style: error == null ? AppType.body : AppType.body.copyWith(color: context.colors.danger),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Remark(error: error, padding: EdgeInsets.fromLTRB(_padding.left + _beforeText, 0, _padding.right, 12)),
        ],
      ),
    );
  }
}

/// One choice among several, with a picture before it.
class RadioRow extends StatelessWidget {
  const RadioRow({required this.title, required this.on, required this.onTap, super.key, this.note, this.leading});

  final Widget? leading;
  final String title;
  final String? note;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    button: false,
    checked: on,
    choice: true,
    row: true,
    radius: BorderRadius.circular(12),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 9, 16, 9),
        child: Row(
          children: [
            if (leading case final leading?) ...[
              _Dimmed(when: onTap == null, child: leading),
              const SizedBox(width: 12),
            ],
            // The note can be the reason, so it stays readable.
            Expanded(
              child: _Words(title: title, note: note, titleOff: onTap == null),
            ),
            const SizedBox(width: 12),
            _Dimmed(
              when: onTap == null,
              child: RadioPicture(on: on),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A choice that cannot be made now looks like it.
class _Dimmed extends StatelessWidget {
  const _Dimmed({required this.when, required this.child});

  final bool when;
  final Widget child;

  @override
  Widget build(BuildContext context) => Opacity(opacity: when ? 0.5 : 1, child: child);
}

class _Words extends StatelessWidget {
  const _Words({required this.title, required this.note, this.titleOff = false});

  final String title;
  final bool titleOff;
  final String? note;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      _Dimmed(
        when: titleOff,
        child: Text(title, style: AppType.bodyStrong),
      ),
      if (note case final note?) Text(note, style: AppType.small.copyWith(color: context.colors.inkFaint)),
    ],
  );
}

/// One entry of [ConnectedButtons].
@immutable
final class Choice<T> {
  const Choice(this.value, this.label, {this.icon, this.count});

  final T value;
  final String label;
  final LucideIcon? icon;

  /// A small number behind the word, such as "3" or "99+". Null for none.
  final String? count;
}

/// Two to four buttons in one row, of which one is chosen. The chosen pill slides from one to the other on a spring. Where the
/// longest word needs more room than there is, all of them become smaller together.
class ConnectedButtons<T> extends StatelessWidget {
  const ConnectedButtons({
    required this.choices,
    required this.value,
    required this.onChanged,
    required this.label,
    super.key,
  });

  static const _gap = 3.0;
  static const _icon = 17.0;
  static const _between = 6.0;
  static const _round = Radius.circular(24);
  static const _slight = Radius.circular(8);

  final List<Choice<T>> choices;
  final T value;
  final ValueChanged<T> onChanged;

  /// What is chosen here, for screen readers.
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final chosen = choices.indexWhere((choice) => choice.value == value);
    final widest = choices.map((choice) => _widthOf(context, choice)).reduce(math.max);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: label,
      child: SpringBetween(
        target: chosen.toDouble(),
        builder: (context, place) => CustomPaint(
          painter: _PillPainter(place, choices.length, ground: colors.segment, pill: colors.segmentChosen),
          child: Row(
            children: [
              for (final (index, choice) in choices.indexed) ...[
                if (index > 0) const SizedBox(width: _gap),
                Expanded(
                  child: _segment(
                    context,
                    choice,
                    Color.lerp(
                      colors.onSegmentChosen,
                      colors.inkSoft,
                      // The word changes its colour while the pill passes under it.
                      ((place - index).abs() * 1.6).clamp(0, 1),
                    )!,
                    chosen: index == chosen,
                    width: widest,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// What [choice] takes at its full size.
  static double _widthOf<T>(BuildContext context, Choice<T> choice) {
    double textWidth(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    final Choice(:label, :icon, :count) = choice;
    return textWidth(label, AppType.segment) +
        (icon == null ? 0 : _icon + _between) +
        (count == null ? 0 : _between + textWidth(count, AppType.captionStrong));
  }

  Widget _segment(BuildContext context, Choice<T> choice, Color ink, {required bool chosen, required double width}) =>
      Pressable(
        onTap: () => onChanged(choice.value),
        selected: chosen,
        radius: BorderRadius.circular(24),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: width),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (choice.icon case final icon?) ...[
                    AppIcon(icon, size: _icon, stroke: 2.2, color: ink),
                    const SizedBox(width: _between),
                  ],
                  Text(choice.label, style: AppType.segment.copyWith(color: ink)),
                  if (choice.count case final count?) ...[
                    const SizedBox(width: _between),
                    Text(count, style: AppType.captionStrong.copyWith(color: ink)),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
}

class _PillPainter extends CustomPainter {
  const _PillPainter(this.place, this.count, {required this.ground, required this.pill});

  final double place;
  final int count;
  final Color ground;
  final Color pill;

  @override
  void paint(Canvas canvas, Size size) {
    const gap = ConnectedButtons._gap;
    const round = ConnectedButtons._round;
    const slight = ConnectedButtons._slight;
    final width = (size.width - gap * (count - 1)) / count;
    final paint = Paint()..color = ground;
    for (var i = 0; i < count; i++) {
      // Under the pill a segment has the pill's own corners, so that nothing of it looks out.
      final inner = Radius.lerp(slight, round, (1 - (place - i).abs()).clamp(0, 1))!;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(i * (width + gap), 0, width, size.height),
          topLeft: i == 0 ? round : inner,
          bottomLeft: i == 0 ? round : inner,
          topRight: i == count - 1 ? round : inner,
          bottomRight: i == count - 1 ? round : inner,
        ),
        paint,
      );
    }
    if (place < -0.5) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(place * (width + gap), 0, width, size.height), round),
      Paint()..color = pill,
    );
  }

  @override
  bool shouldRepaint(_PillPainter old) =>
      old.place != place || old.count != count || old.ground != ground || old.pill != pill;
}

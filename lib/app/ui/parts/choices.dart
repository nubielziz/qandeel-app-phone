import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/between.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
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
        builder: (context, place, _) {
          final t = place.clamp(0.0, 1.0);
          // The knob grows from 16 to 24 while it slides from its left to its right place.
          final size = 16 + 8 * t;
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
                offset: Offset(6 + 16 * place, 0),
                child: Container(
                  width: size,
                  height: size,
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
          );
        },
      ),
    );
  }
}

/// The box of a checkbox; the row around it takes the tap.
class CheckPicture extends StatelessWidget {
  const CheckPicture({required this.on, super.key});

  final bool on;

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
            border: Border.all(color: Color.lerp(colors.control, colors.primary, t)!, width: 2),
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
        builder: (context, place, _) {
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
    duration: Motion.draw,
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

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    return MergeSemantics(
      child: Semantics(
        toggled: on,
        child: Pressable(
          onTap: change == null ? null : () => change(!on),
          button: false,
          shrinks: false,
          radius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 68),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 9, 16, 9),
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
      ),
    );
  }
}

/// A checkbox with its sentence. [wrong] colours the sentence when the person went on without it.
class CheckRow extends StatelessWidget {
  const CheckRow({required this.label, required this.on, required this.onChanged, super.key, this.wrong = false});

  /// The sentence; it may hold links.
  final Widget label;
  final bool on;
  final ValueChanged<bool>? onChanged;
  final bool wrong;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    return MergeSemantics(
      child: Semantics(
        checked: on,
        child: Pressable(
          onTap: change == null ? null : () => change(!on),
          button: false,
          shrinks: false,
          radius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(1),
                    child: CheckPicture(on: on),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DefaultTextStyle.merge(
                      style: AppType.body.copyWith(color: wrong ? context.colors.danger : null),
                      child: label,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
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
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      inMutuallyExclusiveGroup: true,
      checked: on,
      child: Pressable(
        onTap: onTap,
        button: false,
        shrinks: false,
        radius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 9, 16, 9),
            child: Row(
              children: [
                if (leading case final leading?) ...[leading, const SizedBox(width: 12)],
                Expanded(
                  child: _Words(title: title, note: note),
                ),
                const SizedBox(width: 12),
                RadioPicture(on: on),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Words extends StatelessWidget {
  const _Words({required this.title, required this.note});

  final String title;
  final String? note;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(title, style: AppType.bodyStrong),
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

  /// A small number behind the word, for example of unread notifications.
  final int? count;
}

/// Two to four buttons in one row, of which one is chosen. The chosen pill slides from one to the other on a spring.
class ConnectedButtons<T> extends StatelessWidget {
  const ConnectedButtons({
    required this.choices,
    required this.value,
    required this.onChanged,
    required this.label,
    super.key,
  });

  static const _gap = 3.0;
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
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: label,
      child: SpringBetween(
        target: chosen.toDouble(),
        builder: (context, place, _) => CustomPaint(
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
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _segment(BuildContext context, Choice<T> choice, Color ink, {required bool chosen}) => Pressable(
    onTap: () => onChanged(choice.value),
    selected: chosen,
    shrinks: false,
    radius: BorderRadius.circular(24),
    child: Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      alignment: Alignment.center,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (choice.icon case final icon?) ...[
              AppIcon(icon, size: 17, stroke: 2.2, color: ink),
              const SizedBox(width: 6),
            ],
            Text(choice.label, style: AppType.segment.copyWith(color: ink)),
            if (choice.count case final count? when count > 0) ...[
              const SizedBox(width: 6),
              Text('$count', style: AppType.captionStrong.copyWith(color: ink)),
            ],
          ],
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

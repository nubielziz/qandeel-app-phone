import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';

/// Makes [child] a button for fingers, keyboards and screen readers. It gives way under the finger and springs back.
///
/// The action runs at once; the motion only accompanies it.
class Pressable extends StatefulWidget {
  const Pressable({
    required this.onTap,
    required this.child,
    super.key,
    this.radius = const BorderRadius.all(Radius.circular(16)),
    this.label,
    this.button = true,
    this.selected,
    this.onLongPress,
    this.shrinks = true,
  });

  /// Null while the action is not possible; a screen reader then says so.
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget child;

  /// The outline that a keyboard's focus shows.
  final BorderRadius radius;

  /// Replaces what a screen reader would read from [child].
  final String? label;
  final bool button;
  final bool? selected;

  /// Off where the whole row reacts in another way.
  final bool shrinks;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> with SingleTickerProviderStateMixin {
  /// 0 at rest, 1 under the finger; the spring may pass both.
  late final AnimationController _press = AnimationController.unbounded(vsync: this, value: 0);
  bool _held = false;
  bool _focused = false;

  void _down(TapDownDetails _) {
    if (!widget.shrinks || context.stillMotion) return;
    _held = true;
    _press.animateTo(1, duration: Motion.touch, curve: Motion.enterCurve).whenCompleteOrCancel(() {
      if (mounted && !_held) _springBack();
    });
  }

  /// A quick tap still shows the whole press: the spring starts when the finger is up and the press is complete.
  void _up() {
    if (!_held) return;
    _held = false;
    if (!_press.isAnimating) _springBack();
  }

  void _springBack() => _press.springTo(0, Motion.press);

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return Semantics(
      container: true,
      button: widget.button,
      enabled: enabled,
      selected: widget.selected,
      label: widget.label,
      excludeSemantics: widget.label != null,
      onTap: widget.label == null ? null : widget.onTap,
      child: FocusableActionDetector(
        enabled: enabled,
        onShowFocusHighlight: (focused) => setState(() => _focused = focused),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap?.call())},
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? _down : null,
          onTapUp: enabled ? (_) => _up() : null,
          onTapCancel: enabled ? _up : null,
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          child: AnimatedBuilder(
            animation: _press,
            builder: (context, child) => Transform.scale(scale: 1 - (1 - Motion.pressed) * _press.value, child: child),
            child: CustomPaint(
              foregroundPainter: _focused ? _FocusRing(widget.radius, context.colors.accent) : null,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

class _FocusRing extends CustomPainter {
  const _FocusRing(this.radius, this.color);

  final BorderRadius radius;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
    radius.toRRect(Offset.zero & size).inflate(3),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = color,
  );

  @override
  bool shouldRepaint(_FocusRing old) => old.radius != radius || old.color != color;
}

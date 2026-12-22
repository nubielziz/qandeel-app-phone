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
    this.readsChild = false,
    this.button = true,
    this.link = false,
    this.selected,
    this.checked,
    this.toggled,
    this.choice = false,
    this.busy = false,
    this.row = false,
  });

  /// Null while the action is not possible; a screen reader then says so.
  final VoidCallback? onTap;
  final Widget child;

  /// The outline that a keyboard's focus shows.
  final BorderRadius radius;

  /// Replaces what a screen reader would read from [child].
  final String? label;

  /// Whether [child] is read after [label], because it has links of its own.
  final bool readsChild;
  final bool button;

  /// Whether it is a link inside a sentence.
  final bool link;
  final bool? selected;
  final bool? checked;
  final bool? toggled;

  /// Whether it is one of several of which only one can be on.
  final bool choice;

  /// Its request is on its way: it takes no tap, keeps the keyboard's focus and is read out.
  final bool busy;

  /// A row over the whole width of a card: its ground darkens under the finger instead of shrinking.
  final bool row;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> with SingleTickerProviderStateMixin {
  /// 0 at rest, 1 under the finger; the spring may pass both.
  late final AnimationController _press = AnimationController.unbounded(vsync: this, value: 0);
  bool _held = false;
  bool _focused = false;

  void _down(TapDownDetails _) {
    _held = true;
    if (context.stillMotion) {
      // A ground that darkens is no movement.
      if (widget.row) _press.value = 1;
      return;
    }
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

  void _springBack() {
    if (context.stillMotion) {
      _press.value = 0;
    } else {
      _press.springTo(0, Motion.press);
    }
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onTap = widget.busy ? null : widget.onTap;
    final enabled = onTap != null;
    final ground = context.colors.pressed;
    return Semantics(
      // One part for a screen reader, which also holds the keyboard's focus.
      container: true,
      child: FocusableActionDetector(
        enabled: enabled || widget.busy,
        onShowFocusHighlight: (focused) => setState(() => _focused = focused),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => onTap?.call())},
        child: _named(
          onTap,
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            // Its tap is named once, by [_named].
            excludeFromSemantics: true,
            onTapDown: enabled ? _down : null,
            onTapUp: enabled ? (_) => _up() : null,
            onTapCancel: enabled ? _up : null,
            onTap: onTap,
            child: AnimatedBuilder(
              animation: _press,
              builder: (context, child) => widget.row
                  ? ColoredBox(
                      color: ground.withValues(alpha: ground.a * _press.value.clamp(0, 1)),
                      child: child,
                    )
                  : Transform.scale(scale: 1 - (1 - Motion.pressed) * _press.value, child: child),
              child: CustomPaint(
                foregroundPainter: _focused
                    // Around the control; a row reaches the edge of its card, which would cut the ring off.
                    ? _FocusRing(widget.radius, context.colors.accent, out: widget.row ? -2 : 3)
                    : null,
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _named(VoidCallback? onTap, Widget child) => Semantics(
    button: widget.button,
    link: widget.link ? true : null,
    enabled: onTap != null,
    selected: widget.selected,
    checked: widget.checked,
    toggled: widget.toggled,
    inMutuallyExclusiveGroup: widget.choice ? true : null,
    liveRegion: widget.busy,
    label: widget.label,
    excludeSemantics: widget.label != null && !widget.readsChild,
    onTap: onTap,
    child: child,
  );
}

class _FocusRing extends CustomPainter {
  const _FocusRing(this.radius, this.color, {required this.out});

  final BorderRadius radius;
  final Color color;
  final double out;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
    radius.toRRect(Offset.zero & size).inflate(out),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = color,
  );

  @override
  bool shouldRepaint(_FocusRing old) => old.radius != radius || old.color != color || old.out != out;
}

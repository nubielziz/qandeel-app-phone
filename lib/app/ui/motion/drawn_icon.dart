import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';

/// An icon that is the answer to something: it draws itself, and so does the next one that takes its place.
class DrawnIcon extends StatefulWidget {
  const DrawnIcon(this.icon, {super.key, this.size = 24, this.stroke = 2, this.color, this.first = true, this.chosen});

  final LucideIcon icon;
  final double size;
  final double stroke;
  final Color? color;

  /// False where the first icon is simply there, also when it comes back, and only another one is news.
  final bool first;

  /// For an icon that stays and can be chosen: it draws itself again when this becomes true, over its own faint shape.
  final bool? chosen;

  @override
  State<DrawnIcon> createState() => _DrawnIconState();
}

class _DrawnIconState extends State<DrawnIcon> with SingleTickerProviderStateMixin {
  /// How much of an icon is seen before its line comes.
  static const _faint = 0.32;

  late final AnimationController _draw = AnimationController(
    vsync: this,
    duration: Motion.draw,
    value: widget.first ? 0 : 1,
  );
  late final CurvedAnimation _stroke = CurvedAnimation(parent: _draw, curve: Motion.changeCurve);
  late final LucideIcon _usual;

  @override
  void initState() {
    super.initState();
    _usual = widget.icon;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _go();
  }

  @override
  void didUpdateWidget(DrawnIcon old) {
    super.didUpdateWidget(old);
    if (old.icon != widget.icon) {
      _draw.value = !widget.first && widget.icon == _usual ? 1 : 0;
    } else if ((widget.chosen ?? false) && !(old.chosen ?? false)) {
      _draw.value = 0;
    }
    _go();
  }

  void _go() {
    if (_draw.isCompleted) return;
    context.stillMotion ? _draw.value = 1 : _draw.forward();
  }

  @override
  void dispose() {
    _stroke.dispose();
    _draw.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final DrawnIcon(:icon, :size, :stroke, :color, :chosen) = widget;
    final drawn = AppIcon(icon, size: size, stroke: stroke, color: color, progress: _stroke);
    if (chosen == null) return drawn;
    return Stack(
      children: [
        FadeTransition(
          opacity: _draw.drive(_BeforeTheLine()),
          child: AppIcon(icon, size: size, stroke: stroke, color: color),
        ),
        drawn,
      ],
    );
  }
}

/// The faint shape goes once the line is there: two lines over each other would look bolder than one.
class _BeforeTheLine extends Animatable<double> {
  @override
  double transform(double t) => t == 1 ? 0 : _DrawnIconState._faint;
}

import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/orbit/orbit_shape.dart';
import 'package:imei_hub/app/ui/parts/plate.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';

/// The stage of an order as the ring tells it: how far the ball has gone.
enum OrbitStage {
  pending(72),
  paid(151),
  processing(265),
  completed(360),
  rejected(360);

  const OrbitStage(this.travelled);

  final double travelled;

  bool get isOver => this == completed || this == rejected;
}

/// The ring of one order around the picture of its service.
///
/// When [stage] changes, the band grows from where it is on screen to the new stage and the ball travels at its head. A completed
/// order closes the ring, its light swells once and a check draws itself; a refused one turns grey while it closes.
class OrderOrbit extends StatefulWidget {
  const OrderOrbit({
    required this.size,
    required this.stage,
    required this.child,
    super.key,
    this.from,
    this.play = true,
    this.fills = false,
    this.mark = false,
    this.onOver,
  });

  final double size;
  final OrbitStage stage;

  /// The logo or the picture on the plate.
  final Widget child;
  final bool fills;

  /// Where the ball starts when the ring first appears; null shows the stage at once.
  final double? from;

  /// While false, a ring that starts at [from] shows neither band nor ball yet.
  final bool play;

  /// Whether an order that is over shows a check or a cross on the plate.
  final bool mark;

  /// Called when the closing ring has told its news, so that the result or the refund can follow.
  final VoidCallback? onOver;

  @override
  State<OrderOrbit> createState() => _OrderOrbitState();
}

class _OrderOrbitState extends State<OrderOrbit> with TickerProviderStateMixin {
  late final ValueNotifier<OrbitValue> _value;
  late final AnimationController _travel = AnimationController(vsync: this, duration: Motion.ring)..addListener(_move);
  late final AnimationController _news = AnimationController(vsync: this, duration: Motion.swell)..addListener(_move);
  late final AnimationController _mark = AnimationController(vsync: this, duration: Motion.draw);
  late final CurvedAnimation _markStroke = CurvedAnimation(parent: _mark, curve: Motion.changeCurve);

  double _from = 0;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    final start = widget.from;
    if (start == null) {
      _value = ValueNotifier(_settled(widget.stage));
      _mark.value = 1;
      _started = true;
    } else {
      _value = ValueNotifier(widget.play ? OrbitValue(start) : OrbitValue.empty);
    }
  }

  static OrbitValue _settled(OrbitStage stage) =>
      OrbitValue(stage.travelled, spent: stage == OrbitStage.rejected ? 1 : 0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _start();
    // "Remove animations" was switched on while the ring moves. A ring whose news has begun has let it be felt already.
    if (context.stillMotion && (_travel.isAnimating || _news.isAnimating)) _go(felt: _news.isAnimating);
  }

  void _start() {
    if (_started || !widget.play) return;
    _started = true;
    _value.value = OrbitValue(widget.from ?? 0);
    _go();
  }

  @override
  void didUpdateWidget(OrderOrbit old) {
    super.didUpdateWidget(old);
    if (!_started) {
      _start();
    } else if (old.stage != widget.stage) {
      _go();
    }
  }

  /// Leaves from the angle on screen, also in the middle of an earlier move. A way that begins again leaves from its start.
  void _go({bool felt = false}) {
    // First of all: every controller that is set below calls [_move].
    final shown = _value.value.travelled;
    _from = shown > widget.stage.travelled ? 0 : shown;
    _travel.value = 0;
    _news.value = 0;
    _mark.value = 0;
    if (context.stillMotion) {
      _value.value = _settled(widget.stage);
      _mark.value = 1;
      if (widget.stage == OrbitStage.completed && !felt) Haptics.success();
      if (widget.stage.isOver) WidgetsBinding.instance.addPostFrameCallback((_) => _over());
      return;
    }
    _travel.forward().whenComplete(_arrived);
  }

  void _arrived() {
    if (!mounted || !widget.stage.isOver) return;
    // The light swells or fades, the mark draws itself, and only then the result or the refund may follow.
    _news.forward().whenComplete(_over);
    _mark.forward();
    if (widget.stage == OrbitStage.completed) Haptics.success();
  }

  void _over() {
    if (mounted) widget.onOver?.call();
  }

  void _move() {
    final way = Motion.ringCurve.transform(_travel.value);
    final news = _news.value;
    _value.value = OrbitValue(
      lerpDouble(_from, widget.stage.travelled, way)!,
      // Grey while it closes: a ring that closes in gold means success everywhere.
      spent: widget.stage == OrbitStage.rejected ? Motion.changeCurve.transform(_travel.value) : 0,
      light: widget.stage == OrbitStage.completed ? Motion.swellCurve.transform(news) : 0,
    );
  }

  @override
  void dispose() {
    _markStroke.dispose();
    _travel.dispose();
    _news.dispose();
    _mark.dispose();
    _value.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final over = widget.mark && widget.stage.isOver;
    final done = widget.stage == OrbitStage.completed;
    // On a small plate the mark is smaller, so that the picture stays seen.
    final scale = math.min(1.0, Plate.sizeIn(widget.size) / 66);
    return ExcludeSemantics(
      child: Orbit(
        size: Size.square(widget.size),
        value: _value,
        waits: !widget.stage.isOver,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Plate.inRing(widget.size, fills: widget.fills, child: widget.child),
            if (over)
              Positioned(
                right: -9 * scale,
                bottom: -9 * scale,
                child: ScaleTransition(
                  scale: _markStroke,
                  child: Container(
                    width: 34 * scale,
                    height: 34 * scale,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: done ? AppColors.markDone : AppColors.markRefused,
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: context.colors.stage, spreadRadius: 4 * scale)],
                    ),
                    child: AppIcon(
                      done ? LucideIcons.check : LucideIcons.x,
                      size: 19 * scale,
                      stroke: 3,
                      color: AppColors.onStage,
                      progress: _markStroke,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

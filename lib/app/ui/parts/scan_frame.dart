import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/loop.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';

/// The frame over the camera picture. A line sweeps it while the app looks for a number; when one is [found], the frame snaps
/// onto it.
class ScanFrame extends StatefulWidget {
  const ScanFrame({required this.frame, super.key, this.found, this.size = Size.infinite});

  /// Where the frame waits, in the picture.
  final Rect frame;

  /// Where the number is in the picture, or null while the app looks.
  final Rect? found;
  final Size size;

  @override
  State<ScanFrame> createState() => _ScanFrameState();
}

class _ScanFrameState extends State<ScanFrame> with SingleTickerProviderStateMixin {
  late final AnimationController _snap = AnimationController.unbounded(
    vsync: this,
    value: widget.found == null ? 0 : 1,
  );
  Rect _from = Rect.zero;
  Rect _to = Rect.zero;

  Rect get _place => Rect.fromLTRB(
    lerpDouble(_from.left, _to.left, _snap.value)!,
    lerpDouble(_from.top, _to.top, _snap.value)!,
    lerpDouble(_from.right, _to.right, _snap.value)!,
    lerpDouble(_from.bottom, _to.bottom, _snap.value)!,
  );

  @override
  void initState() {
    super.initState();
    _from = _to = widget.found ?? widget.frame;
  }

  @override
  void didUpdateWidget(ScanFrame old) {
    super.didUpdateWidget(old);
    final target = widget.found ?? widget.frame;
    if (target == _to) return;
    _from = _place;
    _to = target;
    if (widget.found != null && old.found == null) Haptics.found();
    if (context.stillMotion) {
      _snap.value = 1;
    } else {
      _snap.value = 0;
      _snap.springTo(1, Motion.snap, velocity: 0);
    }
  }

  @override
  void dispose() {
    _snap.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Loop(
      period: Motion.sweep,
      back: true,
      rest: 0.5,
      running: widget.found == null,
      builder: (context, sweep) => RepaintBoundary(
        child: CustomPaint(
          size: widget.size,
          painter: _FramePainter(this, Listenable.merge([_snap, sweep]), sweep, looking: widget.found == null),
        ),
      ),
    ),
  );
}

class _FramePainter extends CustomPainter {
  _FramePainter(this.state, Listenable repaint, this.sweep, {required this.looking}) : super(repaint: repaint);

  static const _corner = 28.0;
  static const _arm = 34.0;

  final _ScanFrameState state;
  final Animation<double> sweep;
  final bool looking;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = state._place;
    final radius = Radius.circular(_corner.clamp(0, frame.shortestSide / 2).toDouble());
    final window = RRect.fromRectAndRadius(frame, radius);
    canvas.drawDRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.zero),
      window,
      Paint()..color = AppColors.scanShade,
    );

    if (looking) {
      const margin = 16.0;
      final y = lerpDouble(frame.top + margin, frame.bottom - margin, Motion.loopCurve.transform(sweep.value))!;
      final line = RRect.fromLTRBR(frame.left + 14, y - 1.5, frame.right - 14, y + 1.5, const Radius.circular(2));
      canvas
        ..drawRRect(
          line.inflate(3),
          Paint()
            ..color = AppColors.scanLine.withValues(alpha: 0.75)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
        )
        ..drawRRect(line, Paint()..color = AppColors.dark.accentInk);
    }

    // Only the corners of the outline are drawn.
    final outline = Path()..addRRect(window.inflate(1));
    final arm = _arm.clamp(0, frame.shortestSide * 0.42).toDouble();
    final corners = Path();
    for (final corner in [frame.topLeft, frame.topRight, frame.bottomLeft, frame.bottomRight]) {
      corners.addRect(Rect.fromCenter(center: corner, width: 2 * arm, height: 2 * arm));
    }
    canvas
      ..save()
      ..clipPath(corners)
      ..drawPath(
        outline,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = AppColors.onStage,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.looking != looking || old.sweep != sweep || old.state != state;
}

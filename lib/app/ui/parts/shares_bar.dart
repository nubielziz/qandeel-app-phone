import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/seen.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';

/// How one whole is divided, as a thin bar on the stage. It has no words: the figures beside it say what each part is, with a
/// [ShareDot] of the same colour. The bar is uncovered from its start when it is first seen.
class SharesBar extends StatelessWidget {
  const SharesBar(this.parts, {super.key});

  static const _outer = Radius.circular(5);
  static const _inner = Radius.circular(2);

  /// What each part counts, and its colour. A part of nothing is not drawn.
  final List<(int, Color)> parts;

  @override
  Widget build(BuildContext context) {
    final parts = [
      for (final part in this.parts)
        if (part.$1 > 0) part,
    ];
    if (parts.isEmpty) parts.add((1, AppColors.stageTrack));
    // The smallest part can still be seen.
    final least = (parts.fold(0, (sum, part) => sum + part.$1) / 60).ceil();
    return ExcludeSemantics(
      child: SizedBox(
        height: 10,
        child: PlayOnce(
          duration: Motion.ring,
          builder: (context, way) => ClipRect(
            clipper: _Uncovered(way),
            child: Row(
              children: [
                for (final (index, (count, color)) in parts.indexed) ...[
                  if (index > 0) const SizedBox(width: 3),
                  Expanded(
                    flex: math.max(count, least),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.horizontal(
                          left: index == 0 ? _outer : _inner,
                          right: index == parts.length - 1 ? _outer : _inner,
                        ),
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Uncovered extends CustomClipper<Rect> {
  const _Uncovered(this.way) : super(reclip: way);

  final Animation<double> way;

  @override
  Rect getClip(Size size) => Offset.zero & Size(size.width * Motion.ringCurve.transform(way.value), size.height);

  @override
  bool shouldReclip(_Uncovered old) => old.way != way;
}

/// The colour of a part of a [SharesBar], before the name of its figure.
class ShareDot extends StatelessWidget {
  const ShareDot(this.color, {super.key});

  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    child: const SizedBox.square(dimension: 8),
  );
}

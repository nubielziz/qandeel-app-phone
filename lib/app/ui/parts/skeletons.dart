import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/loop.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/parts/cards.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// Lets the grey shapes under it breathe together. [label] tells a screen reader what is being loaded.
class Breathing extends StatelessWidget {
  const Breathing({required this.label, required this.child, super.key});

  static const _low = 0.55;

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    label: label,
    child: ExcludeSemantics(
      child: Loop(
        period: Motion.breath ~/ 2,
        back: true,
        rest: 0,
        builder: (context, breath) => FadeTransition(
          opacity: breath.drive(Tween(begin: 1.0, end: _low).chain(CurveTween(curve: Motion.loopCurve))),
          child: RepaintBoundary(child: child),
        ),
      ),
    ),
  );
}

/// One grey shape: a line of text, a picture or a button that is still to come.
class Bone extends StatelessWidget {
  const Bone({super.key, this.width, this.height = 11, this.radius, this.onStage = false});

  /// Null for the whole width.
  final double? width;
  final double height;
  final double? radius;

  /// Whether it lies on the dark stage.
  final bool onStage;

  @override
  Widget build(BuildContext context) => Container(
    width: width ?? double.infinity,
    height: height,
    decoration: BoxDecoration(
      color: onStage ? AppColors.stageQuiet : context.colors.bone,
      borderRadius: BorderRadius.circular(radius ?? height / 2),
    ),
  );
}

/// The shape of a [ServiceCard], with the same height.
class ServiceCardBones extends StatelessWidget {
  const ServiceCardBones({super.key, this.tall = false});

  /// As the card's.
  final bool tall;

  @override
  Widget build(BuildContext context) {
    return Surface(
      radius: 18,
      clips: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: ServiceCard.pictureHeightOf(tall: tall),
            color: context.colors.boneWide,
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: ServiceCard.nameHeightOf(context),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 3),
                      const Bone(),
                      const SizedBox(height: 7),
                      if (ServiceRow.columnsOf(context) > 1) ...const [
                        FractionallySizedBox(widthFactor: 0.88, child: Bone()),
                        SizedBox(height: 7),
                      ],
                      const FractionallySizedBox(widthFactor: 0.56, child: Bone()),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: context.lineOf(AppType.caption),
                  child: const Align(alignment: Alignment.centerLeft, child: Bone(width: 44, height: 10)),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: math.max(36, context.lineOf(AppType.price)),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [Bone(width: 58, height: 16), Bone(width: 36, height: 36, radius: 12)],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The shape of a group of rows with an icon, a title and a note.
class RowBones extends StatelessWidget {
  const RowBones({super.key, this.count = 4, this.switches = false});

  final int count;

  /// Whether a [SwitchRow] comes in place of each, which is higher than a [LinkRow].
  final bool switches;

  @override
  Widget build(BuildContext context) => Surface(
    child: Column(
      children: [
        for (var i = 0; i < count; i++)
          Container(
            height: (switches ? SwitchRow.heightWithNote(context) : LinkRow.heightWithNote(context)) + (i == 0 ? 0 : 1),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              border: i == 0 ? null : Border(top: BorderSide(color: context.colors.line)),
            ),
            child: Row(
              children: [
                const Bone(width: 36, height: 36),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [Bone(width: 118), SizedBox(height: 9), Bone(width: 172, height: 10)],
                  ),
                ),
                Bone(width: 52, height: switches ? 32 : 12),
              ],
            ),
          ),
      ],
    ),
  );
}

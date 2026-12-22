import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/drawn_icon.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/motion/seen.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/orbit/orbit_shape.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// Tells on a dark stage why there is nothing to see, and what to do now: an empty list, or a page that could not be read.
///
/// The ring stands at its very start, for a way that has not begun. The ball comes there once, when the message is first seen.
class StageMessage extends StatelessWidget {
  const StageMessage({
    required this.icon,
    required this.title,
    required this.text,
    super.key,
    this.reference,
    this.actions = const [],
    this.card = true,
    this.live = false,
  });

  static const _ring = 236.0;
  static const _start = 22.0;

  static final Animatable<OrbitValue> _coming = Animatable.fromCallback(
    (way) => OrbitValue.coming(Motion.ringCurve.transform(way), rest: _start),
  );

  final LucideIcon icon;
  final String title;
  final String text;

  /// The small print for the support, when the shop gave one.
  final String? reference;

  /// The buttons, the main one first.
  final List<Widget> actions;

  /// A card on the page; false where the message fills a dark page itself.
  final bool card;

  /// Whether its words are read out when it takes the place of something else on the same page.
  final bool live;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // A phone with little room and large text gives its place to the words.
    final small = MediaQuery.sizeOf(context).height < 700;
    final ring = small ? _ring * 0.66 : _ring;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Heading(
          Text(title, textAlign: TextAlign.center, style: AppType.title),
          apart: !live,
        ),
        const SizedBox(height: 8),
        Text(
          text,
          textAlign: TextAlign.center,
          style: AppType.body.copyWith(color: colors.stageInkSoft),
        ),
        if (reference case final reference?) ...[
          const SizedBox(height: 6),
          Text(
            reference,
            textAlign: TextAlign.center,
            style: AppType.caption.copyWith(color: colors.stageInkSoft),
          ),
        ],
      ],
    );
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: SizedBox(
              height: ring * 0.86,
              child: OverflowBox(
                maxHeight: ring,
                child: PlayOnce(
                  duration: Motion.ring,
                  builder: (context, way) => Orbit(
                    size: Size.square(ring),
                    shape: OrbitShape.box(ring, ball: 0.856),
                    value: way.drive(_coming),
                    track: AppColors.stageOrbit,
                    waits: false,
                    child: Container(
                      width: ring * 0.39,
                      height: ring * 0.39,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.stageQuiet,
                        borderRadius: BorderRadius.circular(ring * 0.115),
                      ),
                      child: DrawnIcon(icon, size: ring * 0.178, stroke: 1.8, color: AppColors.onStage),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (live) Semantics(container: true, liveRegion: true, child: words) else words,
          for (final (index, action) in actions.indexed) ...[SizedBox(height: index == 0 ? 22 : 10), action],
        ],
      ),
    );
    if (!card) {
      return DefaultTextStyle.merge(
        style: const TextStyle(color: AppColors.onStage),
        child: content,
      );
    }
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: colors.stageLine),
      ),
      child: Stage(radius: BorderRadius.circular(28), glowHeight: 210, glowStrength: 0.42, edge: false, child: content),
    );
  }
}

/// Says that the phone is offline and how old the content below is.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({required this.onRetry, super.key, this.note});

  /// For example "Prices from 10:43".
  final String? note;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Stage(
    radius: BorderRadius.circular(18),
    glowHeight: 58,
    edge: false,
    padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
    child: Row(
      children: [
        const AppIcon(LucideIcons.wifiOff, size: 22, color: AppColors.gold),
        const SizedBox(width: 12),
        Expanded(
          // Only a node with words of its own is read out when it appears.
          child: Semantics(
            container: true,
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('You are offline', style: AppType.bodyStrong),
                if (note case final note?)
                  Text(note, style: AppType.small.copyWith(color: context.colors.stageInkSoft)),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        Pressable(
          onTap: onRetry,
          radius: BorderRadius.circular(13),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: AppColors.stageQuiet, borderRadius: BorderRadius.circular(13)),
            child: Text('Try again', style: AppType.smallStrong.copyWith(color: AppColors.onStage)),
          ),
        ),
      ],
    ),
  );
}

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/service_tile.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/seen.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/parts/voice_wave.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/features/catalog/domain/home.dart';
import 'package:imei_hub/features/catalog/presentation/home_parts.dart';
import 'package:imei_hub/features/shop/domain/shop_label.dart';

/// One section of the home page, as the staff arranged it.
class HomeSectionView extends StatelessWidget {
  const HomeSectionView(this.section, {super.key});

  final HomeSection section;

  @override
  Widget build(BuildContext context) => switch (section) {
    final ServicesSection section => _Services(section),
    final ImagesSection section => _Images(section),
    VoiceSearchSection(:final title, :final voice) => _Voice(title, voice),
  };
}

/// The frame of a section: a title over a row that scrolls sideways, on a soft ground when the staff wants it seen.
class _Frame extends StatelessWidget {
  const _Frame({
    required this.title,
    required this.subtitle,
    required this.label,
    required this.highlighted,
    required this.row,
    this.onAll,
  });

  final String title;
  final String? subtitle;
  final ShopLabel? label;
  final bool highlighted;

  /// What stands under the title; it gets the distance to the sides.
  final Widget Function(double side) row;
  final VoidCallback? onAll;

  /// With the pixel above the cards that their outline needs.
  static const _underTitle = 7.0;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HomeTitle(title, subtitle: subtitle, label: label, onAll: onAll),
        const SizedBox(height: _underTitle),
        row(highlighted ? 14 : AppPage.side),
      ],
    );
    if (!highlighted) {
      return Padding(
        padding: const EdgeInsets.only(top: homeGap),
        child: content,
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppPage.side, _panelGap, AppPage.side, 0),
      child: _Highlight(child: content),
    );
  }
}

/// The distance above a section that is a panel of its own.
const _panelGap = 24.0;

/// The soft ground of a section that stands out. In the dark theme it is darker, with a light from above and a thin outline.
class _Highlight extends StatelessWidget {
  const _Highlight({required this.child});

  static const _corners = BorderRadius.all(Radius.circular(24));

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final night = colors.night;
    final ground = Color.lerp(colors.accentSoft, colors.page, night / 2)!;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: _corners,
        gradient: RadialGradient(
          center: Alignment.topCenter,
          radius: 1,
          colors: [
            Color.alphaBlend(colors.primary.withValues(alpha: 0.2 * night), ground),
            ground,
          ],
        ),
        border: Border.all(color: colors.accentInk.withValues(alpha: 0.15 * night)),
      ),
      child: ClipRRect(
        borderRadius: _corners,
        child: Padding(padding: const EdgeInsets.only(top: 14, bottom: 16), child: child),
      ),
    );
  }
}

class _Services extends StatelessWidget {
  const _Services(this.section);

  static const _gap = 10.0;

  static double _widthOf(BuildContext context, HomeCardSize size) => context.largeText
      ? 280
      : switch (size) {
          HomeCardSize.full => 168,
          HomeCardSize.compact => 156,
        };

  final ServicesSection section;

  @override
  Widget build(BuildContext context) {
    final all = section.viewAll;
    return _Frame(
      title: section.title,
      subtitle: section.subtitle,
      label: section.label,
      highlighted: section.highlighted,
      onAll: all == null ? null : () => Go.of(context).to(all),
      // One line of cards also where staff asked for more rows: those are for a wider screen, as on the website.
      row: (side) => SingleChildScrollView(
        key: PageStorageKey('home_section_${section.id}'),
        scrollDirection: Axis.horizontal,
        // Room for the line around the cards.
        padding: EdgeInsets.fromLTRB(side, 1, side, 2),
        child: Row(
          spacing: _gap,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final service in section.services)
              SizedBox(
                width: _widthOf(context, section.cardSize),
                child: ServiceTile(service, place: 'home ${section.id}'),
              ),
          ],
        ),
      ),
    );
  }
}

class _Images extends StatelessWidget {
  const _Images(this.section);

  static const _gap = 10.0;
  static const _widest = 352.0;

  final ImagesSection section;

  @override
  Widget build(BuildContext context) {
    final images = section.images;
    return _Frame(
      title: section.title,
      subtitle: section.subtitle,
      label: section.label,
      highlighted: section.highlighted,
      row: (side) => LayoutBuilder(
        builder: (context, room) {
          final whole = room.maxWidth - 2 * side;
          final width = images.length == 1 ? whole : math.min(whole * 0.85, _widest);
          return SingleChildScrollView(
            key: PageStorageKey('home_section_${section.id}'),
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.fromLTRB(side, 1, side, 2),
            child: Row(
              spacing: _gap,
              children: [
                for (final image in images)
                  SizedBox(
                    width: width,
                    // All have the shape of the first one, so the row is level.
                    height: width * images.first.height / images.first.width,
                    child: HomePictureCard(image, width: width),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// How the shop's Telegram bot finds a service from a voice note: an example, the steps and the way to the bot.
class _Voice extends ConsumerWidget {
  const _Voice(this.title, this.voice);

  static const _side = 18.0;

  final String title;
  final VoiceSearch voice;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final notices = NoticeHost.of(context);
    if (!await ref.read(externalLauncherProvider).openOutside(voice.bot.address)) {
      notices.problem('Telegram could not be opened.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final soft = context.colors.stageInkSoft;
    final example = voice.examples.firstOrNull;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppPage.side, _panelGap, AppPage.side, 0),
      child: Stage(
        radius: BorderRadius.circular(24),
        edge: false,
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: _side),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(voice.eyebrow, style: AppType.captionStrong.copyWith(color: AppColors.gold)),
                  const SizedBox(height: 6),
                  Heading(Text(title, style: AppType.title)),
                  const SizedBox(height: 8),
                  Text(voice.body, style: AppType.body.copyWith(color: soft)),
                  if (example != null) ...[const SizedBox(height: 16), _Example(example)],
                ],
              ),
            ),
            if (voice.steps.isNotEmpty) ...[const SizedBox(height: 12), _Steps(voice.steps)],
            Padding(
              padding: const EdgeInsets.fromLTRB(_side, 16, _side, 0),
              child: AppButton(
                voice.cta,
                icon: LucideIcons.send,
                kind: ButtonKind.stage,
                onTap: () => unawaited(_open(context, ref)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What a customer says, and what the bot makes of it. The voice is heard once, then the answer comes.
class _Example extends StatelessWidget {
  const _Example(this.example);

  final VoiceExample example;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.stageRaised,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.stageLine),
      ),
      child: PlayOnce(
        id: 'home_voice',
        duration: Motion.story,
        builder: (context, way) {
          final heard = way.drive(CurveTween(curve: const Interval(0, 0.78)));
          final answered = way.drive(CurveTween(curve: const Interval(0.78, 1, curve: Motion.enterCurve)));
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                spacing: 10,
                children: [
                  const AppIcon(LucideIcons.mic, size: 17, color: AppColors.gold),
                  Expanded(child: VoiceWave(heard)),
                ],
              ),
              const SizedBox(height: 8),
              Text('\u201c${example.transcript}\u201d', style: AppType.body),
              const SizedBox(height: 10),
              FadeTransition(
                opacity: answered,
                // A screen reader does not wait for the picture.
                alwaysIncludeSemantics: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 10,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: (context.lineOf(AppType.bodyStrong) - 17) / 2),
                      child: AppIcon(
                        LucideIcons.check,
                        size: 17,
                        stroke: 2.6,
                        color: AppColors.gold,
                        progress: answered,
                      ),
                    ),
                    Expanded(child: Text(example.understood, style: AppType.bodyStrong)),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps(this.steps);

  static const _width = 196.0;

  final List<VoiceStep> steps;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'How it works',
      child: SingleChildScrollView(
        key: const PageStorageKey('home_steps'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: _Voice._side),
        child: IntrinsicHeight(
          child: Row(
            spacing: 8,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, step) in steps.indexed)
                MergeSemantics(
                  child: Container(
                    width: context.largeText ? _width * 1.3 : _width,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: colors.stageRaised,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: colors.stageLine),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${index + 1}', style: AppType.captionStrong.copyWith(color: AppColors.gold)),
                        const SizedBox(height: 4),
                        Text(step.title, style: AppType.bodyStrong),
                        const SizedBox(height: 2),
                        Text(step.body, style: AppType.small.copyWith(color: colors.stageInkSoft)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The grey shapes of a row of services, while the sections are read.
class HomeSectionBones extends StatelessWidget {
  const HomeSectionBones({super.key});

  @override
  Widget build(BuildContext context) => Breathing(
    label: 'Loading the services',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: homeGap),
        const HomeTitleBones(),
        const SizedBox(height: _Frame._underTitle),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(AppPage.side, 1, AppPage.side, 2),
          child: Row(
            spacing: _Services._gap,
            children: [
              for (var i = 0; i < 3; i++)
                SizedBox(width: _Services._widthOf(context, HomeCardSize.full), child: const ServiceCardBones()),
            ],
          ),
        ),
      ],
    ),
  );
}

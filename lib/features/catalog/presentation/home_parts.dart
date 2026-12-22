import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/logos.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/common/service_tile.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/application/home_controllers.dart';
import 'package:imei_hub/features/catalog/domain/catalog_query.dart';
import 'package:imei_hub/features/catalog/domain/chosen_categories.dart';
import 'package:imei_hub/features/catalog/domain/home.dart';
import 'package:imei_hub/features/catalog/presentation/categories_sheet.dart';
import 'package:imei_hub/features/checkout/application/checkout_providers.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:imei_hub/features/shop/domain/shop_label.dart';
import 'package:imei_hub/features/shop/domain/shop_menu.dart';

/// Between two sections of the home page.
const homeGap = 22.0;

/// How dark the theme is, from 0 to 1, so that both looks fade into each other while it changes.
double nightOf(AppColors colors) => colors.stageEdge.a / AppColors.dark.stageEdge.a;

/// The title of a part of the home page, with the staff's label and the way to all of it.
class HomeTitle extends StatelessWidget {
  const HomeTitle(
    this.title, {
    super.key,
    this.subtitle,
    this.label,
    this.onAll,
    this.padding = const EdgeInsets.symmetric(horizontal: AppPage.side),
  });

  /// The height of a title of one line, for the grey shape in its place.
  static double heightOf(BuildContext context) => math.max(48, context.lineOf(AppType.heading));

  final String title;
  final String? subtitle;
  final ShopLabel? label;
  final VoidCallback? onAll;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Semantics(header: true, child: Text(title, style: AppType.heading)),
                    if (label case final label?) LabelMark(label),
                  ],
                ),
              ),
              if (onAll case final onAll?) ...[
                const SizedBox(width: 12),
                LinkButton('View all', icon: LucideIcons.arrowRight, onTap: onAll),
              ],
            ],
          ),
        ),
        if (subtitle case final subtitle?)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(subtitle, style: AppType.small.copyWith(color: context.colors.inkFaint)),
          ),
      ],
    ),
  );
}

/// Leads back to the checkout that was left before it was paid. A merchant has none.
class HomeCheckout extends ConsumerWidget {
  const HomeCheckout({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final merchant = ref.watch(accountProvider.select((account) => account?.family.isMerchant ?? false));
    final unfinished = ref.watch(unfinishedCheckoutProvider);
    return Opening(
      child: merchant || unfinished == null
          ? null
          : Padding(
              // The room under it is for the line around the card, which the opening would cut.
              padding: const EdgeInsets.fromLTRB(AppPage.side, 16, AppPage.side, 2),
              child: RowGroup(
                children: [
                  LinkRow(
                    leading: const IconTile(LucideIcons.shoppingCart, tone: Tone.accent, size: 40),
                    title: 'Continue your checkout',
                    note: 'You started an order but did not finish paying.',
                    end: AppIcon(LucideIcons.chevronRight, size: 18, color: context.colors.inkFaint),
                    onTap: () => Go.of(context).to(AppDestination.checkoutResume(unfinished.token)),
                  ),
                ],
              ),
            ),
    );
  }
}

/// The kinds of services the shop has, each with its picture.
class HomeTypes extends ConsumerWidget {
  const HomeTypes({super.key});

  static const _gap = 10.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.fromLTRB(AppPage.side, 16, AppPage.side, 0),
    child: Loaded(
      ref.watch(shopConfigProvider),
      waiting: Breathing(
        label: 'Loading the kinds of services',
        child: _rows(context, List.filled(3, const _TypeBones())),
      ),
      onRetry: ref.read(shopConfigProvider.notifier).refresh,
      // The shop has these while its settings cannot be read, as its menu does.
      failure: (_) => _cards(context, defaultServiceTypes, const []),
      builder: (config) => _cards(context, config.serviceTypes, config.menu),
    ),
  );

  Widget _cards(BuildContext context, List<ServiceType> types, List<ShopMenuItem> menu) => _rows(context, [
    for (final type in types)
      if (type != ServiceType.unknown)
        _TypeCard(
          type,
          label: menu
              .where((item) => item.kind == ShopMenuKind.serviceType && item.serviceType == type)
              .firstOrNull
              ?.label,
        ),
  ]);

  static Widget _rows(BuildContext context, List<Widget> cards) {
    // Four look better in two rows of two, and a large text needs the room of two.
    final beside = context.largeText || cards.length == 4 ? 2 : 3;
    return Column(
      spacing: _gap,
      children: [
        for (var from = 0; from < cards.length; from += beside)
          Row(
            spacing: _gap,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [for (final card in cards.skip(from).take(beside)) Expanded(child: card)],
          ),
      ],
    );
  }
}

class _TypeCard extends StatelessWidget {
  const _TypeCard(this.type, {this.label});

  static const _pictureHeight = 80.0;

  final ServiceType type;
  final ShopLabel? label;

  /// The part of the picture that matters, where the card cuts it.
  Alignment get _centre => switch (type) {
    ServiceType.imei => const Alignment(0, -0.4),
    ServiceType.server => const Alignment(0, 0.1),
    ServiceType.remote => const Alignment(0.4, 0),
    _ => Alignment.center,
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // The bright pictures sink into the cards of the dark theme.
    final night = nightOf(colors);
    final picture = switch (type) {
      ServiceType.rent ||
      ServiceType.unknown => Center(child: AppIcon(iconOfType(type), size: 32, stroke: 1.8, color: colors.accentInk)),
      _ => Image.asset(
        'assets/images/service-${type.wire}.webp',
        fit: BoxFit.cover,
        alignment: _centre,
        excludeFromSemantics: true,
        gaplessPlayback: true,
      ),
    };
    return Pressable(
      onTap: () => Go.of(context).to(AppDestination.services(types: [type.wire])),
      radius: BorderRadius.circular(18),
      child: Surface(
        radius: 18,
        clips: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: _pictureHeight,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: colors.sunken),
                  picture,
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0, -0.16),
                        radius: 1.3,
                        colors: [
                          colors.surface.withValues(alpha: 0.36 * night),
                          colors.surface.withValues(alpha: 0.46 * night),
                          colors.surface.withValues(alpha: 0.92 * night),
                        ],
                        stops: const [0.2, 0.5, 1],
                      ),
                    ),
                  ),
                  if (label case final label?) Positioned(top: 7, left: 7, right: 7, child: _Start(LabelMark(label))),
                ],
              ),
            ),
            Container(
              constraints: const BoxConstraints(minHeight: 38),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Text(nameOfType(type), style: AppType.bodyStrong.copyWith(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lets a label be as wide as its word where its place is wider.
class _Start extends StatelessWidget {
  const _Start(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(alignment: Alignment.topLeft, child: child);
}

class _TypeBones extends StatelessWidget {
  const _TypeBones();

  @override
  Widget build(BuildContext context) => Surface(
    radius: 18,
    clips: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(height: _TypeCard._pictureHeight, color: context.colors.boneWide),
        SizedBox(
          height: math.max(38, context.lineOf(AppType.bodyStrong) + 8),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Align(alignment: Alignment.centerLeft, child: Bone(width: 56, height: 12)),
          ),
        ),
      ],
    ),
  );
}

/// The banners of the shop. A swipe turns to the next one, and the dots under them say how many there are.
class HomeBanners extends ConsumerWidget {
  const HomeBanners({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Loaded(
    ref.watch(homeBannersProvider),
    waiting: Breathing(
      label: 'Loading the banners',
      child: LayoutBuilder(
        builder: (context, room) {
          final width = _Banners.widthIn(room.maxWidth);
          return Padding(
            padding: const EdgeInsets.fromLTRB(AppPage.side, 16, AppPage.side, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              heightFactor: 1,
              child: Bone(width: width, height: width / _Banners.usualRatio, radius: _Banners.radius),
            ),
          );
        },
      ),
    ),
    onRetry: ref.read(homeBannersProvider.notifier).refresh,
    failure: (_) => const SizedBox.shrink(),
    builder: (banners) => banners.isEmpty ? const SizedBox.shrink() : _Banners(banners),
  );
}

class _Banners extends StatefulWidget {
  const _Banners(this.banners);

  static const radius = 22.0;
  static const usualRatio = 1.5;
  static const _gap = 10.0;

  /// What the next banner shows of itself.
  static const _peek = 43.0;

  static double widthIn(double room) => math.min(room - AppPage.side - _gap - _peek - AppPage.side, 480);

  final List<HomePicture> banners;

  @override
  State<_Banners> createState() => _BannersState();
}

class _BannersState extends State<_Banners> {
  int _shown = 0;

  void _turn(ScrollMetrics row, double step) {
    final last = widget.banners.length - 1;
    // The last ones may not reach the start of the row; a row that fits as a whole stays at its first.
    final page = row.extentBefore > 0 && row.extentAfter < 1 ? last : (row.pixels / step).round().clamp(0, last);
    if (page != _shown) setState(() => _shown = page);
  }

  @override
  Widget build(BuildContext context) {
    final banners = widget.banners;
    final several = banners.length > 1;
    final shown = math.min(_shown, banners.length - 1);
    return LayoutBuilder(
      builder: (context, room) {
        final width = several
            ? _Banners.widthIn(room.maxWidth)
            : math.min(room.maxWidth - 2 * AppPage.side, 560).toDouble();
        final step = width + _Banners._gap;
        final first = banners.first;
        return Column(
          children: [
            SizedBox(
              // All have the shape of the first one, as far as a banner can have it.
              height: 16 + width / (first.width / first.height).clamp(1.2, 2.6),
              child: NotificationListener<Notification>(
                onNotification: (note) {
                  // The second one also tells of the place that is found again after the row was out of sight.
                  final row = switch (note) {
                    ScrollUpdateNotification(:final metrics) || ScrollMetricsNotification(:final metrics) => metrics,
                    _ => null,
                  };
                  if (row != null) _turn(row, step);
                  return false;
                },
                child: ListView.separated(
                  key: const PageStorageKey('home_banners'),
                  scrollDirection: Axis.horizontal,
                  physics: _Snapping(step: step),
                  padding: const EdgeInsets.fromLTRB(AppPage.side, 16, AppPage.side, 0),
                  itemCount: banners.length,
                  separatorBuilder: (_, _) => const SizedBox(width: _Banners._gap),
                  itemBuilder: (_, index) => SizedBox(
                    width: width,
                    child: HomePictureCard(banners[index], width: width),
                  ),
                ),
              ),
            ),
            if (several) _Dots(count: banners.length, shown: shown),
          ],
        );
      },
    );
  }
}

/// Which one of several is on screen.
class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.shown});

  final int count;
  final int shown;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: 'Banner ${shown + 1} of $count',
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var i = 0; i < count; i++)
              AnimatedContainer(
                duration: context.motion(Motion.change),
                curve: Motion.changeCurve,
                width: i == shown ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: i == shown ? colors.ink : colors.control,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Lets a row of cards stop with a card at its start, the next one after a flick.
class _Snapping extends ScrollPhysics {
  const _Snapping({required this.step, super.parent});

  final double step;

  @override
  _Snapping applyTo(ScrollPhysics? ancestor) => _Snapping(step: step, parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(ScrollMetrics position, double velocity) {
    if (position.outOfRange) return super.createBallisticSimulation(position, velocity);
    final tolerance = toleranceFor(position);
    final page = position.pixels / step;
    final target = switch (velocity) {
      final speed when speed > tolerance.velocity => page.floorToDouble() + 1,
      final speed when speed < -tolerance.velocity => page.ceilToDouble() - 1,
      _ => page.roundToDouble(),
    };
    final place = (target * step).clamp(position.minScrollExtent, position.maxScrollExtent);
    if ((place - position.pixels).abs() < tolerance.distance) return null;
    return ScrollSpringSimulation(spring, position.pixels, place, velocity, tolerance: tolerance);
  }

  @override
  bool get allowImplicitScrolling => false;
}

/// A picture of the staff: a banner or one of a section. Its title stands on its ground until it is loaded, and in its place.
class HomePictureCard extends StatelessWidget {
  const HomePictureCard(this.picture, {required this.width, super.key});

  final HomePicture picture;

  /// About how wide it is shown.
  final double width;

  static const _corners = BorderRadius.all(Radius.circular(_Banners.radius));

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final destination = picture.destination;
    final card = DecoratedBox(
      decoration: BoxDecoration(borderRadius: _corners, boxShadow: colors.cardShadow),
      child: ClipRRect(
        borderRadius: _corners,
        child: ApiPicture(
          picture.picturePath,
          width: width,
          instead: Container(
            color: colors.stage,
            alignment: Alignment.bottomLeft,
            padding: const EdgeInsets.all(18),
            child: Text(
              picture.title,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: AppType.subheading.copyWith(color: AppColors.onStage),
            ),
          ),
        ),
      ),
    );
    if (destination == null) {
      return Semantics(
        image: true,
        label: picture.title,
        child: ExcludeSemantics(child: card),
      );
    }
    return Pressable(onTap: () => Go.of(context).to(destination), label: picture.title, radius: _corners, child: card);
  }
}

/// The categories staff put first, else the largest ones.
class HomeCategories extends ConsumerWidget {
  const HomeCategories({super.key});

  static const _width = 84.0;

  /// The distance to the banners.
  static const _above = 26.0;

  static Future<void> _showAll(BuildContext context) async {
    final routes = Go.of(context);
    final choice = await showCategoriesSheet(context, CatalogQuery());
    if (choice != null) routes.to(AppDestination.services(categories: [?choice.category?.slug]));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Loaded(
    ref.watch(topCategoriesProvider),
    waiting: const _CategoryBones(),
    onRetry: ref.read(catalogCategoriesProvider.notifier).refresh,
    failure: (_) => const SizedBox.shrink(),
    builder: (categories) => categories.isEmpty
        ? const SizedBox.shrink()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: _above),
              HomeTitle('Top Categories', onAll: () => _showAll(context)),
              SingleChildScrollView(
                key: const PageStorageKey('home_categories'),
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Row(
                  spacing: 8,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [for (final entry in categories) _CategoryMark(entry)],
                ),
              ),
            ],
          ),
  );
}

class _CategoryMark extends StatelessWidget {
  const _CategoryMark(this.entry);

  static const _circle = 72.0;

  final CategoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (:category, :name, :label) = entry;
    // The mark is the category's own, not of the name staff gave the row.
    final logo = logoInTitle(category.name);
    return Pressable(
      onTap: () => Go.of(context).to(AppDestination.services(categories: [category.slug])),
      label: label == null ? name : '$name, ${label.text}',
      radius: BorderRadius.circular(18),
      child: SizedBox(
        width: context.largeText ? HomeCategories._width * 1.6 : HomeCategories._width,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Container(
                  width: _circle,
                  height: _circle,
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(color: colors.plate, shape: BoxShape.circle, boxShadow: colors.cardShadow),
                  child: logo == null
                      ? Center(
                          child: AppIcon(
                            iconOfType(category.type),
                            size: 28,
                            stroke: 1.8,
                            // The plate is light in both themes.
                            color: AppColors.light.accentInk,
                          ),
                        )
                      : Image.asset(logo, fit: BoxFit.contain, excludeFromSemantics: true, gaplessPlayback: true),
                ),
                if (label != null)
                  Positioned(
                    // Wider than the circle where the word needs it.
                    left: -30,
                    right: -30,
                    top: _circle - 10,
                    child: Center(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(9),
                          boxShadow: [BoxShadow(color: colors.page, spreadRadius: 2)],
                        ),
                        child: LabelMark(label),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              name,
              maxLines: context.largeText ? 4 : 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppType.captionStrong,
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryBones extends StatelessWidget {
  const _CategoryBones();

  @override
  Widget build(BuildContext context) => Breathing(
    label: 'Loading the categories',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: HomeCategories._above),
        const HomeTitleBones(),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(
            spacing: 8,
            children: [
              for (var i = 0; i < 5; i++)
                SizedBox(
                  width: HomeCategories._width,
                  child: Column(
                    children: [
                      const Bone(width: _CategoryMark._circle, height: _CategoryMark._circle),
                      SizedBox(
                        height: 12 + 2 * context.lineOf(AppType.captionStrong),
                        child: const Center(child: Bone(width: 60)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// The grey shape of a [HomeTitle].
class HomeTitleBones extends StatelessWidget {
  const HomeTitleBones({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: HomeTitle.heightOf(context),
    child: const Padding(
      padding: EdgeInsets.symmetric(horizontal: AppPage.side),
      child: Align(alignment: Alignment.centerLeft, child: Bone(width: 148, height: 16)),
    ),
  );
}

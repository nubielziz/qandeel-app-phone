import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:material_ui/material_ui.dart';

/// The [ServiceCard]s of one row of a grid, or under each other when the text is large.
class ServiceRow extends StatelessWidget {
  const ServiceRow(this.cards, {super.key});

  /// At most [columnsOf].
  final List<Widget> cards;

  static const gap = 10.0;

  /// How many cards stand beside each other: with a large text half of the width is too narrow for a name.
  static int columnsOf(BuildContext context) => context.largeText ? 1 : 2;

  @override
  Widget build(BuildContext context) => columnsOf(context) == 1
      ? Column(spacing: gap, mainAxisSize: MainAxisSize.min, children: cards)
      : Row(
          spacing: gap,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final card in cards) Expanded(child: card),
            // A card that is alone keeps its size.
            for (var i = cards.length; i < 2; i++) const Expanded(child: SizedBox()),
          ],
        );
}

/// One service in a grid: its picture, name, delivery time and price. All texts come ready to show.
class ServiceCard extends StatelessWidget {
  const ServiceCard({
    required this.name,
    required this.price,
    required this.picture,
    required this.onTap,
    super.key,
    this.priceName,
    this.time,
    this.fills = false,
    this.heroTag,
    this.obstacle,
    this.badge,
    this.tall = false,
  });

  /// Stands in place of a price that is none.
  static const notAvailable = 'Not available';

  /// With the line under it.
  static double pictureHeightOf({required bool tall}) => tall ? 125 : 109;

  /// The least room of the name: with three lines the prices of two cards stand side by side.
  static double nameHeightOf(BuildContext context) =>
      (ServiceRow.columnsOf(context) == 1 ? 2 : 3) * context.lineOf(AppType.service);

  final String name;

  /// Null while it is still being read: a grey shape stands there.
  final String? price;

  /// What a screen reader says when [price] is no amount: a dash, or none yet.
  final String? priceName;
  final String? time;
  final Widget picture;

  /// Whether [picture] is a photo that covers the head of the card; a logo stands in its middle.
  final bool fills;
  final VoidCallback? onTap;

  /// Lets the picture fly to the page of the service.
  final Object? heroTag;

  /// Why the service cannot be bought now, for a screen reader: the cart is then grey. Null when it can.
  final String? obstacle;

  /// A word on the corner of the picture, such as "Best match".
  final String? badge;

  /// The higher picture of the search.
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final frame = Container(
      height: pictureHeightOf(tall: tall),
      width: double.infinity,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, -0.08),
          radius: 0.9,
          colors: [colors.pictureCentre, colors.pictureMid, colors.pictureEdge],
          stops: const [0, 0.52, 1],
        ),
        border: Border(bottom: BorderSide(color: colors.line)),
      ),
      child: fills ? SizedBox.expand(child: picture) : CardLogo(picture, tall: tall),
    );
    final head = heroTag == null ? frame : Hero(tag: heroTag!, child: frame);
    return Pressable(
      onTap: onTap,
      radius: BorderRadius.circular(18),
      child: Surface(
        radius: 18,
        clips: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (badge case final badge?)
              Stack(
                children: [
                  head,
                  Positioned(left: 8, top: 8, child: _Badge(badge)),
                ],
              )
            else
              head,
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(minHeight: nameHeightOf(context)),
                    child: Text(
                      name,
                      maxLines: ServiceRow.columnsOf(context) == 1 ? null : 3,
                      overflow: ServiceRow.columnsOf(context) == 1 ? null : TextOverflow.ellipsis,
                      style: AppType.service,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (time case final time?) ...[
                        AppIcon(LucideIcons.clock, size: 13, color: colors.inkFaint),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            time,
                            maxLines: context.largeText ? null : 1,
                            overflow: context.largeText ? null : TextOverflow.ellipsis,
                            style: AppType.caption.copyWith(color: colors.inkFaint),
                          ),
                        ),
                      ] else
                        const Text('', style: AppType.caption),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: switch (price) {
                          final price? => FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(price, semanticsLabel: priceName, style: AppType.price.tabular),
                          ),
                          null => Semantics(
                            label: priceName,
                            child: const Align(alignment: Alignment.centerLeft, child: Bone(width: 58, height: 16)),
                          ),
                        },
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: obstacle == null ? colors.primary : colors.sunken,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Semantics(
                          // Once is enough.
                          label: price == obstacle ? null : obstacle,
                          child: AppIcon(
                            LucideIcons.shoppingCart,
                            size: 17,
                            stroke: 2.2,
                            color: obstacle == null ? AppColors.onPrimary : colors.inkFaint,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 24),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: context.colors.primary, borderRadius: BorderRadius.circular(12)),
    child: Text(
      text,
      style: AppType.captionStrong.copyWith(color: AppColors.onPrimary, fontWeight: FontWeight.w700),
    ),
  );
}

/// A logo in the head of a [ServiceCard]. Logos are drawn for white, so the dark theme puts a light plate under it.
class CardLogo extends StatelessWidget {
  const CardLogo(this.logo, {super.key, this.tall = false});

  final Widget logo;
  final bool tall;

  @override
  Widget build(BuildContext context) => Center(
    child: Theme.of(context).brightness == Brightness.light
        ? FractionallySizedBox(widthFactor: 0.62, heightFactor: 0.56, child: logo)
        : Container(
            constraints: tall
                ? const BoxConstraints(minWidth: 73, minHeight: 48, maxWidth: 120, maxHeight: 72)
                : const BoxConstraints(minWidth: 66, minHeight: 44, maxWidth: 118, maxHeight: 66),
            padding: EdgeInsets.all(tall ? 14 : 13),
            decoration: BoxDecoration(
              color: context.colors.plate,
              borderRadius: BorderRadius.circular(tall ? 20 : 18),
              boxShadow: const [
                BoxShadow(color: AppColors.plateShade, offset: Offset(0, 10), blurRadius: 20, spreadRadius: -10),
              ],
            ),
            child: logo,
          ),
  );
}

/// An order that is on its way, with its ring.
class RunningOrderCard extends StatelessWidget {
  const RunningOrderCard({
    required this.stage,
    required this.status,
    required this.title,
    required this.picture,
    required this.onTap,
    super.key,
    this.note,
    this.fills = false,
    this.large = false,
  });

  final OrbitStage stage;
  final String status;
  final String title;
  final String? note;
  final Widget picture;
  final bool fills;
  final VoidCallback? onTap;

  /// The card on the head of the home page: a little higher, and it lies on a stage instead of being one.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ring = large ? 98.0 : 84.0;
    final row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: large ? 118 : 96),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 14, 6),
        child: Row(
          children: [
            OrderOrbit(size: ring, stage: stage, fills: fills, child: picture),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(status, style: AppType.captionStrong.copyWith(color: AppColors.gold)),
                  SizedBox(height: large ? 4 : 2),
                  Text(
                    title,
                    maxLines: context.largeText ? null : 2,
                    overflow: context.largeText ? null : TextOverflow.ellipsis,
                    style: (large ? AppType.cardTitleLarge : AppType.cardTitle).copyWith(color: AppColors.onStage),
                  ),
                  if (note case final note?) ...[
                    SizedBox(height: large ? 4 : 2),
                    Text(note, style: (large ? AppType.small : AppType.caption).copyWith(color: colors.stageInkSoft)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
    final corners = BorderRadius.circular(22);
    return Pressable(
      onTap: onTap,
      radius: corners,
      child: large
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: colors.stageRaised,
                borderRadius: corners,
                border: Border.all(color: colors.stageLine),
              ),
              child: row,
            )
          : Stage(radius: corners, glowHeight: 58, edge: false, child: row),
    );
  }
}

import 'dart:math' as math;

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/common/logos.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/common/service_tile.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/plate.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/phone/country.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/catalog/domain/delivery.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';

/// The list with the services of [category].
AppDestination servicesOf(ServiceCategory category) =>
    AppDestination.services(categories: ['${category.id}-${category.name}']);

/// The frame of the page: a picture, and over its lower edge the round sheet with the plate of the logo.
class ServiceSheet extends StatelessWidget {
  const ServiceSheet({
    required this.picture,
    required this.plate,
    required this.badges,
    required this.child,
    super.key,
  });

  static const _corners = 28.0;
  static const _over = 30.0;
  static const _plate = 80.0;

  /// How far the plate reaches over the edge of the sheet.
  static const _plateOver = 28.0;

  final Widget picture;
  final Widget plate;

  /// Beside the plate.
  final List<Widget> badges;
  final Widget child;

  /// The height of the picture; a low phone keeps room for the words.
  static double _heightOf(BuildContext context) => (MediaQuery.sizeOf(context).height * 0.3).clamp(176, 268);

  /// Where the sheet begins.
  static double topOf(BuildContext context) => _heightOf(context) - _over;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final top = topOf(context);
    return Stack(
      children: [
        SizedBox(height: _heightOf(context), width: double.infinity, child: picture),
        Container(
          margin: EdgeInsets.only(top: top),
          decoration: BoxDecoration(
            color: colors.page,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(_corners)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                constraints: const BoxConstraints(minHeight: _plate - _plateOver),
                padding: const EdgeInsets.fromLTRB(AppPage.side + _plate + 12, 12, AppPage.side, 6),
                alignment: Alignment.bottomRight,
                child: Wrap(alignment: WrapAlignment.end, spacing: 6, runSpacing: 6, children: badges),
              ),
              child,
            ],
          ),
        ),
        Positioned(
          left: AppPage.side,
          top: top - _plateOver,
          child: SizedBox.square(dimension: _plate, child: plate),
        ),
      ],
    );
  }
}

/// The picture on the head of the page: the service's own, or the photo of its kind. In the dark theme it sinks into the page.
class ServicePicture extends StatelessWidget {
  const ServicePicture(this.service, {super.key, this.heroTag});

  final Service service;

  /// The tag of the picture that flies here from a card.
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final photo = ServiceArt(type: service.type);
    if (!hasPhoto(service)) {
      return Stack(
        fit: StackFit.expand,
        children: [
          const Stage(edge: false, child: SizedBox.expand()),
          // Light signs in the status bar for as long as the stage is seen behind them, not the part under the sheet.
          Positioned.fill(
            bottom: ServiceSheet._over,
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              value: systemBars(context, overDark: true, ground: colors.page),
              child: const SizedBox.expand(),
            ),
          ),
        ],
      );
    }
    final width = MediaQuery.sizeOf(context).width;
    // The picture of the card is already decoded: it stands there until the larger one is.
    final small = ApiPicture(service.picturePath, instead: photo.fills ? photo.picture() : const SizedBox.expand());
    final picture = ColoredBox(
      color: colors.boneWide,
      child: ColorFiltered(
        colorFilter: _shade(context.night),
        child: ClipRect(
          // Its lower edge lies under the sheet: what the picture shows moves up into the part that is seen.
          child: FractionallySizedBox(
            alignment: Alignment.topCenter,
            heightFactor: 1.09,
            child: ApiPicture(service.picturePath, width: width, instead: small),
          ),
        ),
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        if (heroTag case final tag?)
          Hero(
            tag: tag,
            // It stands here from the start. The one that flies joins it, and lets the buttons and the logo on it through.
            placeholderBuilder: (_, _, picture) => picture,
            flightShuttleBuilder: _joining,
            child: picture,
          )
        else
          picture,
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.06, -0.32),
                radius: 0.9,
                colors: [
                  for (final shade in const [0, 0.25, 0.72, 1]) colors.page.withValues(alpha: shade * context.night),
                ],
                stops: const [0.3, 0.58, 0.84, 1],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// The flying picture, which is gone when it is here. On the way back it comes out of this one.
  static Widget _joining(
    BuildContext _,
    Animation<double> way,
    HeroFlightDirection _,
    BuildContext _,
    BuildContext target,
  ) => FadeTransition(
    opacity: ReverseAnimation(way).drive(CurveTween(curve: const Interval(0, 0.5, curve: Motion.enterCurve))),
    child: (target.widget as Hero).child,
  );

  /// Darker and with more contrast at [night].
  static ColorFilter _shade(double night) {
    final contrast = 1 + 0.35 * night;
    final gain = (1 - 0.4 * night) * contrast;
    final shift = 127.5 * (1 - contrast);
    return ColorFilter.matrix([
      gain, 0, 0, 0, shift, //
      0, gain, 0, 0, shift, //
      0, 0, gain, 0, shift, //
      0, 0, 0, 1, 0, //
    ]);
  }
}

/// The logo of the service on its plate; without one the icon of its kind.
class ServicePlate extends StatelessWidget {
  const ServicePlate(this.service, {super.key, this.heroTag});

  final Service service;

  /// Set when the card shows the logo, which then flies here.
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final Service(:type, :brand, :network, :title) = service;
    final hasLogo = (brandLogo(brand) ?? carrierLogo(network) ?? logoInTitle(title)) != null;
    final plate = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(23),
        boxShadow: [
          ...colors.liftShadow,
          BoxShadow(color: colors.page, spreadRadius: 4),
        ],
      ),
      child: Plate(
        size: 80,
        child: Padding(
          padding: const EdgeInsets.all(9),
          child: hasLogo
              ? ServiceArt(type: type, brand: brand, network: network, title: title).picture(width: 80)
              // The plate is light in both themes.
              : FittedBox(child: AppIcon(iconOfType(type), color: AppColors.light.accentInk)),
        ),
      ),
    );
    return heroTag == null ? plate : Hero(tag: heroTag!, child: plate);
  }
}

/// How long it takes and whether it is in stock, as far as the shop says.
List<Widget> serviceBadges(Service service) => [
  if (service.delivery.time.isNotEmpty) StateBadge(service.delivery.time, icon: LucideIcons.clock),
  ...switch (service.availability) {
    ServiceAvailability.inStock => const [StateBadge('In stock', tone: Tone.success)],
    ServiceAvailability.onRequest => const [StateBadge('On request', tone: Tone.accent)],
    ServiceAvailability.unknown => const <Widget>[],
  },
];

/// What the service is called, with the way to its category.
class ServiceNames extends StatelessWidget {
  const ServiceNames(this.service, {super.key});

  final Service service;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final line = context.lineOf(AppType.smallStrong);
    final large = context.largeText;
    final category = Pressable(
      onTap: () => Go.of(context).to(servicesOf(service.category)),
      radius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            service.category.name,
            maxLines: large ? null : 1,
            overflow: large ? null : TextOverflow.ellipsis,
            style: AppType.smallStrong.copyWith(color: colors.accentInk),
          ),
        ),
      ),
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, namesRoute: true, child: Text(service.title, style: AppType.serviceTitle)),
        if (service.summary.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(service.summary, style: AppType.body.copyWith(color: colors.inkSoft)),
        ],
        if (_chips.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final chip in _chips) StateBadge(chip)]),
        ],
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppPage.side),
      child: large
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [category, words])
          // The room of the link for a finger reaches over the lines around it.
          : Stack(
              children: [
                Padding(
                  padding: EdgeInsets.only(top: 14 + line + 4),
                  child: SizedBox(width: double.infinity, child: words),
                ),
                Positioned(
                  top: math.max(0, 14 - (48 - line) / 2),
                  left: 0,
                  right: 0,
                  child: Align(alignment: Alignment.topLeft, child: category),
                ),
              ],
            ),
    );
  }

  /// What it is for. A brand with a logo is already on the plate.
  List<String> get _chips => [
    if (service.brand.isNotEmpty && brandLogo(service.brand) == null) service.brand,
    if (service.network.isNotEmpty) service.network,
    if (service.country.isNotEmpty) countryName(service.country),
  ];
}

/// The grey shapes of [ServiceNames].
class ServiceNamesBones extends StatelessWidget {
  const ServiceNamesBones({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.fromLTRB(AppPage.side, 18, AppPage.side, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Bone(width: 128),
        SizedBox(height: 14),
        Bone(height: 17),
        SizedBox(height: 10),
        FractionallySizedBox(widthFactor: 0.66, child: Bone(height: 17)),
        SizedBox(height: 4),
      ],
    ),
  );
}

/// A round button that lies on the picture and stays there while the page moves under it.
class OnPictureButton extends StatelessWidget {
  const OnPictureButton(
    this.icon, {
    required this.label,
    required this.onTap,
    super.key,
    this.size = 22,
    this.dark = false,
  });

  final LucideIcon icon;
  final String label;
  final VoidCallback onTap;
  final double size;

  /// Whether it lies on the dark stage, where only its ring sets it off.
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final night = dark ? 1.0 : context.night;
    return Pressable(
      onTap: onTap,
      label: label,
      radius: BorderRadius.circular(24),
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Color.lerp(
            AppColors.light.stage.withValues(alpha: 0.72),
            AppColors.dark.sunken.withValues(alpha: 0.94),
            night,
          ),
          border: Border.all(
            color: AppColors.stageQuiet.withValues(alpha: AppColors.stageQuiet.a * night),
            strokeAlign: BorderSide.strokeAlignOutside,
          ),
        ),
        child: AppIcon(icon, size: size, color: AppColors.onStage),
      ),
    );
  }
}

extension ServiceNight on BuildContext {
  /// 0 in the light theme and 1 in the dark one, and between them while the theme fades.
  double get night => colors.stageEdge.a / AppColors.dark.stageEdge.a;
}

/// Whether there is a photo for the head of the page. Without one it is the dark stage.
bool hasPhoto(Service service) => ServiceArt(type: service.type, picturePath: service.picturePath).fills;

/// Whether the card of [service] shows a photo, which flies to the head of the page; a logo flies to the plate.
bool photoFlies(Service service) => service.art.fills;

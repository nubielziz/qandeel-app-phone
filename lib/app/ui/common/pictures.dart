import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/logos.dart';
import 'package:imei_hub/app/ui/common/media_image.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/core/links/media_path.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';

/// A picture the API serves. It fades in when it had to be loaded; [instead] stands there until then and when it cannot be had.
class ApiPicture extends ConsumerWidget {
  const ApiPicture(
    this.path, {
    required this.instead,
    super.key,
    this.fit = BoxFit.cover,
    this.width = 220,
    this.label,
    this.ground,
  });

  /// As the API wrote it. Anything but a media path shows [instead].
  final String? path;
  final Widget instead;
  final BoxFit fit;

  /// About how wide it is shown: a large picture is decoded no larger than that.
  final double width;

  /// What it shows, for a picture that says something the text beside it does not.
  final String? label;

  /// The light plate a logo lies on: the white around the logo takes this colour.
  final Color? ground;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = mediaPath(this.path);
    if (path == null) return instead;
    final picture = Image(
      image: ResizeImage(
        ref.watch(mediaPicturesProvider)(path),
        width: (width * MediaQuery.devicePixelRatioOf(context)).ceil(),
        policy: ResizeImagePolicy.fit,
      ),
      fit: fit,
      color: ground,
      colorBlendMode: BlendMode.modulate,
      width: double.infinity,
      height: double.infinity,
      excludeFromSemantics: label == null,
      semanticLabel: label,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => instead,
      frameBuilder: (context, child, frame, atOnce) => atOnce
          ? child
          : Stack(
              fit: StackFit.expand,
              children: [
                if (frame == null) instead,
                AnimatedOpacity(
                  opacity: frame == null ? 0 : 1,
                  duration: context.motion(Motion.enter),
                  curve: Motion.enterCurve,
                  child: child,
                ),
              ],
            ),
    );
    return picture;
  }
}

/// The ink of an icon that stands where a logo would: its plate is light in both themes.
final _onPlate = AppColors.light.accentInk;

/// A logo of the app on its plate. Some have a white ground of their own, which takes the colour of the plate.
class _Logo extends StatelessWidget {
  const _Logo(this.file);

  final String file;

  @override
  Widget build(BuildContext context) => Image.asset(
    file,
    fit: BoxFit.contain,
    color: context.colors.plate,
    colorBlendMode: BlendMode.modulate,
    excludeFromSemantics: true,
    gaplessPlayback: true,
  );
}

/// How a service is pictured, as on the website: its own picture, else the logo of its brand or carrier, else the picture of its
/// kind.
@immutable
final class ServiceArt {
  const ServiceArt._(this._path, this._logo, this._type);

  /// [title] helps where the brand is not known, as in a row of an order.
  factory ServiceArt({
    required ServiceType type,
    String? picturePath,
    String brand = '',
    String network = '',
    String? title,
  }) => ServiceArt._(
    mediaPath(picturePath),
    brandLogo(brand) ?? carrierLogo(network) ?? (title == null ? null : logoInTitle(title)),
    type,
  );

  final String? _path;
  final String? _logo;
  final ServiceType _type;

  /// Whether the picture covers its frame; a logo keeps a margin.
  bool get fills => _path != null || (_logo == null && _photo != null);

  /// A `rent` service has no picture of its own kind.
  String? get _photo => switch (_type) {
    ServiceType.imei || ServiceType.server || ServiceType.remote || ServiceType.file => _photoOf(_type.wire),
    ServiceType.rent || ServiceType.unknown => null,
  };

  static String _photoOf(String type) => 'assets/images/service-$type.webp';

  /// The picture for a frame about [width] wide. The margin of a logo is the frame's. A frame that [fills] gives a logo none, so
  /// one that stands in for a photo that is not there gets its own from [framed].
  Widget picture({double width = 220, Widget Function(Widget logo) framed = _withMargin}) {
    final own = switch ((_logo, _photo)) {
      (final logo?, _) => _Logo(logo),
      (_, final photo?) => Image.asset(photo, fit: BoxFit.cover, excludeFromSemantics: true, gaplessPlayback: true),
      _ => _KindIcon(_type),
    };
    final path = _path;
    if (path == null) return own;
    return ApiPicture(path, width: width, instead: _logo == null && _photo != null ? own : framed(own));
  }

  static Widget _withMargin(Widget logo) =>
      Center(child: FractionallySizedBox(widthFactor: 0.62, heightFactor: 0.56, child: logo));

  @override
  bool operator ==(Object other) =>
      other is ServiceArt && other._path == _path && other._logo == _logo && other._type == _type;

  @override
  int get hashCode => Object.hash(_path, _logo, _type);
}

/// The icon of a kind of service.
LucideIcon iconOfType(ServiceType type) => switch (type) {
  ServiceType.imei => LucideIcons.smartphone,
  ServiceType.server => LucideIcons.server,
  ServiceType.rent => LucideIcons.timer,
  ServiceType.remote => LucideIcons.cable,
  ServiceType.file => LucideIcons.fileArchive,
  ServiceType.unknown => LucideIcons.layoutGrid,
};

/// "IMEI", "Server", … as the shop's tabs call them.
String nameOfType(ServiceType type) => switch (type) {
  ServiceType.imei => 'IMEI',
  ServiceType.server => 'Server',
  ServiceType.rent => 'Rent',
  ServiceType.remote => 'Remote',
  ServiceType.file => 'File',
  ServiceType.unknown => 'Other',
};

class _KindIcon extends StatelessWidget {
  const _KindIcon(this.type);

  final ServiceType type;

  @override
  Widget build(BuildContext context) =>
      FittedBox(child: AppIcon(iconOfType(type), size: 32, stroke: 1.8, color: _onPlate));
}

/// The picture of a way to pay: the one staff uploaded, else the logo of its company, else an icon.
class PaymentPicture extends StatelessWidget {
  const PaymentPicture({required this.logoPath, required this.preset, required this.kind, super.key});

  PaymentPicture.of(PaymentMethod method, {super.key})
    : logoPath = method.logoPath,
      preset = method.preset,
      kind = method.iconKind;

  /// A way to pay a checkout. The shop's settings do not say its type: the name of the method does, as on the website.
  PaymentPicture.ofShop(ShopPaymentMethod method, {super.key})
    : logoPath = method.logoPath,
      preset = method.preset,
      kind = switch ('${method.code} ${method.preset ?? ''}'.toLowerCase()) {
        final name when name.contains(RegExp('crypto|usdt|btc|binance|nowpayments')) => PaymentIconKind.crypto,
        final name when name.contains(RegExp('bank|cash|instapay|fawry')) => PaymentIconKind.bank,
        _ => PaymentIconKind.card,
      };

  final String? logoPath;
  final String? preset;
  final PaymentIconKind kind;

  @override
  Widget build(BuildContext context) {
    final own = switch (paymentLogo(preset)) {
      final logo? => _Logo(logo),
      null => FittedBox(
        child: AppIcon(switch (kind) {
          PaymentIconKind.bank => LucideIcons.landmark,
          PaymentIconKind.crypto => LucideIcons.coins,
          PaymentIconKind.transfer => LucideIcons.banknote,
          PaymentIconKind.card => LucideIcons.creditCard,
        }, color: _onPlate),
      ),
    };
    return ApiPicture(logoPath, instead: own, fit: BoxFit.contain, width: 64, ground: context.colors.plate);
  }
}

/// The round flag of a country.
class Flag extends StatelessWidget {
  const Flag(this.country, {super.key, this.size = 24});

  /// ISO 3166-1 alpha-2. A country without a picture, or none, shows a globe.
  final String? country;
  final double size;

  @override
  Widget build(BuildContext context) {
    final globe = AppIcon(LucideIcons.globe, size: size, color: context.colors.inkFaint);
    final code = country?.toLowerCase();
    if (code == null || code.isEmpty) return globe;
    return Image.asset(
      'assets/images/flags/$code.webp',
      width: size,
      height: size,
      excludeFromSemantics: true,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => globe,
    );
  }
}

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/logos.dart';
import 'package:imei_hub/app/ui/common/media_image.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/parts/plate.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/core/links/media_path.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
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
    final own = switch (_photo) {
      final photo? when _logo == null => Image.asset(
        photo,
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        gaplessPlayback: true,
      ),
      _ => mark,
    };
    final path = _path;
    if (path == null) return own;
    return ApiPicture(path, width: width, instead: _logo == null && _photo != null ? own : framed(own));
  }

  /// For a small plate beside the picture: the logo, else the icon of the kind.
  Widget get mark => switch (_logo) {
    final logo? => _Logo(logo),
    null => _KindIcon(_type),
  };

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

/// The method with this [id] from the account's list, for its picture and its kind; null until the list is read, and for a
/// method that is no longer offered.
PaymentMethod? knownMethod(WidgetRef ref, int? id) =>
    id == null ? null : ref.watch(paymentMethodsProvider).value?.where((method) => method.id == id).firstOrNull;

/// The kind of a way to pay a checkout. The shop's settings do not say it: the name of the method does, as on the website.
PaymentIconKind kindOfShopMethod(ShopPaymentMethod method) =>
    switch ('${method.code} ${method.preset ?? ''}'.toLowerCase()) {
      final name when name.contains(RegExp('crypto|usdt|btc|binance|nowpayments')) => PaymentIconKind.crypto,
      final name when name.contains(RegExp('bank|cash|instapay|fawry')) => PaymentIconKind.bank,
      _ => PaymentIconKind.card,
    };

/// A way to pay on its plate: the picture staff uploaded, else the logo of its company, else an icon.
class PaymentPicture extends StatelessWidget {
  const PaymentPicture({
    required this.size,
    required this.preset,
    required this.kind,
    super.key,
    this.logoPath,
    this.lit = false,
  });

  PaymentPicture.of(PaymentMethod method, {required this.size, super.key, this.lit = false})
    : logoPath = method.logoPath,
      preset = method.preset,
      kind = method.iconKind;

  PaymentPicture.ofShop(ShopPaymentMethod method, {required this.size, super.key})
    : logoPath = method.logoPath,
      preset = method.preset,
      kind = kindOfShopMethod(method),
      lit = false;

  /// The logos that bring their own ground or margin, so they fill the plate.
  static const _whole = {'daftar_cash', 'instapay', 'nowpayments'};

  final double size;
  final String? logoPath;
  final String? preset;
  final PaymentIconKind kind;

  /// The plate stands in a ring, whose light falls on it.
  final bool lit;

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
    return Plate(
      size: size,
      line: !lit,
      lit: lit,
      fills: logoPath == null && _whole.contains(preset),
      child: ApiPicture(logoPath, instead: own, fit: BoxFit.contain, width: size, ground: context.colors.plate),
    );
  }
}

/// The picture of the method a payment was made or asked with, which only the account's list knows.
class UsedMethodPicture extends ConsumerWidget {
  const UsedMethodPicture(
    this.methodId, {
    required this.size,
    super.key,
    this.code,
    this.type = MethodType.unknown,
    this.lit = false,
  });

  final int? methodId;
  final double size;

  /// What the payment itself says about a method that is no longer offered. When it says nothing, a sheet of paper stands there.
  final String? code;
  final MethodType type;

  /// The picture stands in a ring, whose light falls on its plate.
  final bool lit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (knownMethod(ref, methodId) case final method?) return PaymentPicture.of(method, size: size, lit: lit);
    final methods = ref.watch(paymentMethodsProvider);
    final hasLogo = paymentLogo(code) != null;
    // An icon that turns into a logo a moment later would look like a mistake: the plate waits empty.
    final waits = methodId != null && !hasLogo && !methods.hasValue && !methods.hasError;
    final kind = switch (type) {
      _ when methodId == null || waits => null,
      MethodType.bank => PaymentIconKind.bank,
      MethodType.usdt => PaymentIconKind.crypto,
      MethodType.wise => PaymentIconKind.transfer,
      MethodType.card => PaymentIconKind.card,
      MethodType.unknown => hasLogo ? PaymentIconKind.card : null,
    };
    if (kind != null) return PaymentPicture(size: size, preset: code, kind: kind, lit: lit);
    return Plate(
      size: size,
      line: !lit,
      lit: lit,
      child: Center(
        child: waits ? null : AppIcon(LucideIcons.fileText, size: size / 2, color: AppColors.light.inkFaint),
      ),
    );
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

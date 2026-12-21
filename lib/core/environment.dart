import 'package:meta/meta.dart';

/// The two environments.
enum AppFlavor { development, production }

/// Public settings of one build, from `config/<environment>.json` (`--dart-define-from-file`). Never a secret: everything
/// in an app can be read by whoever holds it.
@immutable
final class AppEnvironment {
  const AppEnvironment({
    required this.flavor,
    required this.apiBaseUrl,
    required this.shopOrigin,
    required this.turnstileSiteKey,
    this.merchantWhatsApp,
    this.guestCheckout = false,
  });

  /// Reads the values the build was made with. Throws a [StateError] that names a missing one.
  factory AppEnvironment.fromBuild() => AppEnvironment.fromValues(const {
    'APP_ENV': String.fromEnvironment('APP_ENV'),
    'API_BASE_URL': String.fromEnvironment('API_BASE_URL'),
    'SHOP_ORIGIN': String.fromEnvironment('SHOP_ORIGIN'),
    'TURNSTILE_SITE_KEY': String.fromEnvironment('TURNSTILE_SITE_KEY'),
    'MERCHANT_WHATSAPP': String.fromEnvironment('MERCHANT_WHATSAPP'),
    'GUEST_CHECKOUT': String.fromEnvironment('GUEST_CHECKOUT'),
  });

  factory AppEnvironment.fromValues(Map<String, String> values) {
    String need(String name) {
      final value = values[name]?.trim() ?? '';
      if (value.isEmpty) {
        throw StateError('$name is missing: build with --dart-define-from-file=config/<environment>.json');
      }
      return value;
    }

    final flavor = switch (need('APP_ENV')) {
      'production' => AppFlavor.production,
      'development' => AppFlavor.development,
      final other => throw StateError('Unknown APP_ENV: $other'),
    };
    final api = Uri.parse(need('API_BASE_URL'));
    final shop = Uri.parse(need('SHOP_ORIGIN'));
    if (flavor == AppFlavor.production && (api.scheme != 'https' || shop.scheme != 'https')) {
      throw StateError('Production needs https addresses');
    }
    final whatsApp = values['MERCHANT_WHATSAPP']?.trim() ?? '';
    return AppEnvironment(
      flavor: flavor,
      apiBaseUrl: api,
      shopOrigin: shop.origin,
      turnstileSiteKey: need('TURNSTILE_SITE_KEY'),
      merchantWhatsApp: whatsApp.isEmpty ? null : whatsApp,
      guestCheckout: values['GUEST_CHECKOUT'] == 'true',
    );
  }

  final AppFlavor flavor;

  /// The host that serves `/client` and `/store/v1`: in production the shop's own host.
  final Uri apiBaseUrl;

  /// `https://host` of the shop: the `Origin` the API accepts and the host the anti-bot widget is registered for.
  final String shopOrigin;
  final String turnstileSiteKey;

  /// The team's number for merchant applications, or null when it is not configured.
  final String? merchantWhatsApp;

  /// Whether the app offers a checkout without an account. The API allows it, but the website stopped (shop decision 013), so it is
  /// off unless the build turns it on.
  final bool guestCheckout;

  bool get isProduction => flavor == AppFlavor.production;
}

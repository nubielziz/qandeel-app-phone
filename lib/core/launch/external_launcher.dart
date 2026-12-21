import 'package:url_launcher/url_launcher.dart';

/// Opens addresses outside the app.
abstract interface class ExternalLauncher {
  /// Opens a page the person comes back from (a payment page) in the system's secure browser tab.
  Future<bool> openInBrowserTab(Uri address);

  /// Hands an address to another app (WhatsApp, Telegram, the mail app).
  Future<bool> openOutside(Uri address);
}

final class UrlExternalLauncher implements ExternalLauncher {
  const UrlExternalLauncher();

  @override
  Future<bool> openInBrowserTab(Uri address) => launchUrl(address, mode: LaunchMode.inAppBrowserView);

  @override
  Future<bool> openOutside(Uri address) => launchUrl(address, mode: LaunchMode.externalApplication);
}

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens addresses outside the app. Each answers false when the device cannot open the address.
abstract interface class ExternalLauncher {
  /// Opens a page the person comes back from (a payment page) in the system's secure browser tab.
  Future<bool> openInBrowserTab(Uri address);

  /// Hands an address to another app (WhatsApp, Telegram, the mail app).
  Future<bool> openOutside(Uri address);
}

final class UrlExternalLauncher implements ExternalLauncher {
  const UrlExternalLauncher();

  @override
  Future<bool> openInBrowserTab(Uri address) => _open(address, LaunchMode.inAppBrowserView);

  @override
  Future<bool> openOutside(Uri address) => _open(address, LaunchMode.externalApplication);

  /// Android throws, instead of answering false, when no app can open the address.
  static Future<bool> _open(Uri address, LaunchMode mode) async {
    try {
      return await launchUrl(address, mode: mode);
    } on PlatformException {
      return false;
    }
  }
}

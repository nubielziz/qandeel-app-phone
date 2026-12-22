import 'dart:async';

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens addresses outside the app. Each answers false when the device cannot open the address. A second tap before the other app is
/// there opens nothing more.
abstract interface class ExternalLauncher {
  /// Opens a page the person comes back from (a payment page) in the system's secure browser tab.
  Future<bool> openInBrowserTab(Uri address);

  /// Hands an address to another app (WhatsApp, Telegram, the mail app).
  Future<bool> openOutside(Uri address);
}

final class UrlExternalLauncher implements ExternalLauncher {
  /// How long the other app needs at most until it covers this one: the system answers long before.
  static const _arrival = Duration(seconds: 1);

  /// What is being opened, or was a moment ago.
  final Map<Uri, Future<bool>> _opening = {};

  @override
  Future<bool> openInBrowserTab(Uri address) => _openOnce(address, LaunchMode.inAppBrowserView);

  @override
  Future<bool> openOutside(Uri address) => _openOnce(address, LaunchMode.externalApplication);

  Future<bool> _openOnce(Uri address, LaunchMode mode) => _opening.putIfAbsent(address, () => _open(address, mode));

  Future<bool> _open(Uri address, LaunchMode mode) async {
    var opened = false;
    try {
      return opened = await launchUrl(address, mode: mode);
    } on PlatformException {
      // Android throws, instead of answering false, when no app can open the address.
      return false;
    } finally {
      if (opened) {
        Timer(_arrival, () => _opening.remove(address));
      } else {
        unawaited(_opening.remove(address));
      }
    }
  }
}

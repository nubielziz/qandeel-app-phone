import 'package:webview_flutter/webview_flutter.dart';

/// What the anti-bot check needs from the WebView that holds the widget's page.
abstract interface class TurnstileBridge {
  /// The WebView a screen shows, so the person can tap the widget. Created on the first use.
  WebViewController get controller;

  /// Loads the page afresh. [onMessage] receives what the page posts, [onGone] hears that the system ended the page.
  Future<void> load({required void Function(String message) onMessage, required void Function() onGone});

  /// Asks the widget of the loaded page for a new token.
  Future<void> reset();

  /// Stops the page. No message arrives afterwards.
  void dispose();
}

/// What the WebView does with an address it is asked to open.
enum TurnstileNavigation { load, openOutside, refuse }

/// Only the page itself, its empty frames and Cloudflare's challenge address load. Another secure address is a link of the
/// widget and opens outside the app.
TurnstileNavigation turnstileNavigation(String url, {required String shopOrigin}) {
  if (url == '$shopOrigin/' || url == 'about:blank' || url == 'about:srcdoc') return TurnstileNavigation.load;
  final address = Uri.tryParse(url);
  if (address == null || address.scheme != 'https' || address.host.isEmpty) return TurnstileNavigation.refuse;
  return address.origin == 'https://challenges.cloudflare.com'
      ? TurnstileNavigation.load
      : TurnstileNavigation.openOutside;
}

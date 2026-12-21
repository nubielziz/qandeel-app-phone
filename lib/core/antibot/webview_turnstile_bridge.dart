import 'dart:async';
import 'dart:ui' show Color;

import 'package:imei_hub/core/antibot/turnstile_bridge.dart';
import 'package:imei_hub/core/antibot/turnstile_page.dart';
import 'package:imei_hub/core/launch/external_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

/// The widget's page in the system's WebView, under the shop's address, which the site key is registered for.
final class WebViewTurnstileBridge implements TurnstileBridge {
  WebViewTurnstileBridge({
    required this._siteKey,
    required this._shopOrigin,
    required this._launcher,
    this._newController = WebViewController.new,
    this._newDelegate = NavigationDelegate.new,
    this._acceptCookies = _acceptThirdPartyCookies,
  });

  final String _siteKey;
  final String _shopOrigin;
  final ExternalLauncher _launcher;
  final WebViewController Function() _newController;
  final NavigationDelegate Function({
    NavigationRequestCallback? onNavigationRequest,
    WebResourceErrorCallback? onWebResourceError,
  })
  _newDelegate;
  final Future<void> Function(AndroidWebViewController android) _acceptCookies;

  ({WebViewController controller, Future<void> ready})? _view;
  void Function(String message)? _onMessage;
  void Function()? _onGone;
  bool _disposed = false;

  @override
  WebViewController get controller => _ensureView().controller;

  @override
  Future<void> load({required void Function(String message) onMessage, required void Function() onGone}) async {
    _onMessage = onMessage;
    _onGone = onGone;
    final (:controller, :ready) = _ensureView();
    await ready;
    if (_disposed) return;
    await controller.loadHtmlString(turnstilePage(_siteKey), baseUrl: '$_shopOrigin/');
  }

  @override
  Future<void> reset() => controller.runJavaScript(turnstileResetScript);

  @override
  void dispose() {
    _disposed = true;
    _onMessage = null;
    _onGone = null;
    // A WebViewController cannot be closed: an empty page ends the widget's scripts.
    if (_view case final view?) view.controller.loadRequest(Uri.parse('about:blank')).ignore();
  }

  ({WebViewController controller, Future<void> ready}) _ensureView() {
    if (_view case final view?) return view;
    final controller = _newController();
    final ready = _configure(controller);
    // A view that could not be set up is not kept, so the next use builds another. A load still gets the error.
    unawaited(
      ready.catchError((Object _) {
        _view = null;
      }),
    );
    return _view = (controller: controller, ready: ready);
  }

  Future<void> _configure(WebViewController controller) async {
    await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    await controller.addJavaScriptChannel(
      turnstileChannel,
      onMessageReceived: (message) => _onMessage?.call(message.message),
    );
    await controller.setNavigationDelegate(_newDelegate(onNavigationRequest: _decide, onWebResourceError: _onError));
    await controller.setBackgroundColor(const Color(0x00000000));
    if (controller.platform case final AndroidWebViewController android) {
      // The widget is a frame of Cloudflare inside the page, and Android refuses its cookies unless told otherwise.
      await _acceptCookies(android);
    }
  }

  static Future<void> _acceptThirdPartyCookies(AndroidWebViewController android) =>
      AndroidWebViewCookieManager(const PlatformWebViewCookieManagerCreationParams())
          .setAcceptThirdPartyCookies(android, true);

  /// iOS can end the page's process while the app is away; nothing on the page runs after that.
  void _onError(WebResourceError error) {
    if (error.errorType == WebResourceErrorType.webContentProcessTerminated) _onGone?.call();
  }

  NavigationDecision _decide(NavigationRequest request) {
    switch (turnstileNavigation(request.url, shopOrigin: _shopOrigin)) {
      case TurnstileNavigation.load:
        return NavigationDecision.navigate;
      case TurnstileNavigation.openOutside:
        _launcher.openOutside(Uri.parse(request.url)).ignore();
      case TurnstileNavigation.refuse:
    }
    return NavigationDecision.prevent;
  }
}

import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/antibot/turnstile_page.dart';
import 'package:imei_hub/core/antibot/webview_turnstile_bridge.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../../support/test_app.dart';

final class _AndroidPlatform extends Fake implements AndroidWebViewController {}

/// The callbacks the bridge gives the system's WebView.
final class _Delegate extends Fake implements NavigationDelegate {
  _Delegate(this.decide, this.error);

  final NavigationRequestCallback decide;
  final WebResourceErrorCallback error;
}

/// An Android view that records what the bridge does with it.
final class _Controller extends Fake implements WebViewController {
  JavaScriptMode? mode;
  Color? background;
  String? channel;
  late void Function(JavaScriptMessage message) post;
  late _Delegate delegate;
  final List<({String html, String? baseUrl})> pages = [];
  final List<String> scripts = [];
  final List<Uri> requests = [];

  @override
  final AndroidWebViewController platform = _AndroidPlatform();

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async => mode = javaScriptMode;

  @override
  Future<void> addJavaScriptChannel(
    String name, {
    required void Function(JavaScriptMessage message) onMessageReceived,
  }) async {
    channel = name;
    post = onMessageReceived;
  }

  @override
  Future<void> setNavigationDelegate(NavigationDelegate delegate) async => this.delegate = delegate as _Delegate;

  @override
  Future<void> setBackgroundColor(Color color) async => background = color;

  @override
  Future<void> loadHtmlString(String html, {String? baseUrl}) async => pages.add((html: html, baseUrl: baseUrl));

  @override
  Future<void> runJavaScript(String javaScript) async => scripts.add(javaScript);

  @override
  Future<void> loadRequest(
    Uri uri, {
    LoadRequestMethod method = LoadRequestMethod.get,
    Map<String, String> headers = const {},
    Object? body,
  }) async => requests.add(uri);
}

/// A view of a system WebView that is not available: its first setting already fails.
final class _BrokenController extends Fake implements WebViewController {
  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) => Future.error(Exception('no WebView'));
}

void main() {
  late List<WebViewController> views;
  late List<AndroidWebViewController> cookiesAccepted;
  late FakeLauncher launcher;
  late List<String> messages;
  late int gone;

  setUp(() {
    views = [];
    cookiesAccepted = [];
    launcher = FakeLauncher();
    messages = [];
    gone = 0;
  });

  WebViewTurnstileBridge build(WebViewController Function() view) => WebViewTurnstileBridge(
    siteKey: 'site-key',
    shopOrigin: 'https://shop.example',
    launcher: launcher,
    newController: () {
      views.add(view());
      return views.last;
    },
    newDelegate: ({onNavigationRequest, onWebResourceError}) => _Delegate(onNavigationRequest!, onWebResourceError!),
    acceptCookies: (android) async => cookiesAccepted.add(android),
  );

  Future<void> load(WebViewTurnstileBridge bridge) => bridge.load(onMessage: messages.add, onGone: () => gone++);

  test('sets up one view and loads the page under the address of the shop', () async {
    final controller = _Controller();
    final bridge = build(() => controller);
    await load(bridge);
    await load(bridge);

    expect(views, [controller]);
    expect(bridge.controller, same(controller));
    expect(controller.mode, JavaScriptMode.unrestricted);
    expect(controller.channel, turnstileChannel);
    expect(controller.background, const Color(0x00000000));
    expect(cookiesAccepted, [controller.platform]);
    expect(controller.pages, hasLength(2));
    expect(controller.pages.first.baseUrl, 'https://shop.example/');
    expect(controller.pages.first.html, contains('sitekey: "site-key"'));

    await bridge.reset();
    expect(controller.scripts, [turnstileResetScript]);
  });

  test('passes on what the page posts, and hears that the system ended the page', () async {
    final controller = _Controller();
    await load(build(() => controller));

    controller.post(const JavaScriptMessage(message: 'posted'));
    expect(messages, ['posted']);

    controller.delegate.error(
      const WebResourceError(errorCode: -2, description: 'offline', errorType: WebResourceErrorType.hostLookup),
    );
    expect(gone, 0);
    controller.delegate.error(
      const WebResourceError(
        errorCode: 2,
        description: 'ended',
        errorType: WebResourceErrorType.webContentProcessTerminated,
      ),
    );
    expect(gone, 1);
  });

  test('loads only the page and Cloudflare, and opens a link of the widget outside', () async {
    final controller = _Controller();
    await load(build(() => controller));

    Future<NavigationDecision> decide(String url) async =>
        controller.delegate.decide(NavigationRequest(url: url, isMainFrame: true));

    expect(await decide('https://shop.example/'), NavigationDecision.navigate);
    expect(await decide('https://challenges.cloudflare.com/frame'), NavigationDecision.navigate);
    expect(launcher.outside, isEmpty);
    expect(await decide('https://www.cloudflare.com/privacypolicy/'), NavigationDecision.prevent);
    expect(launcher.outside, [Uri.parse('https://www.cloudflare.com/privacypolicy/')]);
    expect(await decide('http://example.com/'), NavigationDecision.prevent);
    expect(launcher.outside, hasLength(1));
  });

  test('after dispose the page is emptied and nothing more arrives', () async {
    final controller = _Controller();
    final bridge = build(() => controller);
    await load(bridge);

    bridge.dispose();
    controller.post(const JavaScriptMessage(message: 'late'));
    controller.delegate.error(
      const WebResourceError(
        errorCode: 2,
        description: 'ended',
        errorType: WebResourceErrorType.webContentProcessTerminated,
      ),
    );

    expect(controller.requests, [Uri.parse('about:blank')]);
    expect(messages, isEmpty);
    expect(gone, 0);
  });

  test('a dispose while the view is being set up loads no page', () async {
    final controller = _Controller();
    final bridge = build(() => controller);

    final loading = load(bridge);
    bridge.dispose();
    await loading;

    expect(controller.pages, isEmpty);
  });

  test('a view that could not be set up is replaced on the next load', () async {
    final bridge = build(_BrokenController.new);
    await expectLater(load(bridge), throwsException);
    await expectLater(load(bridge), throwsException);

    expect(views, hasLength(2));
  });

  test('a view only a screen asked for fails without an unhandled error', () async {
    final bridge = build(_BrokenController.new);
    final first = bridge.controller;
    await pumpEventQueue();

    expect(bridge.controller, isNot(same(first)));
    await pumpEventQueue();
  });
}

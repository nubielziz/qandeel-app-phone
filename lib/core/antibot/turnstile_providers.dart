import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/antibot/turnstile_check.dart';
import 'package:imei_hub/core/antibot/webview_turnstile_bridge.dart';
import 'package:imei_hub/core/core_providers.dart';

/// The app's anti-bot check. `bootstrap` makes it the [humanCheckProvider]; a screen takes the widget's WebView and its
/// state from here.
final turnstileCheckProvider = Provider<TurnstileCheck>((ref) {
  final environment = ref.watch(environmentProvider);
  final check = TurnstileCheck(
    bridge: WebViewTurnstileBridge(
      siteKey: environment.turnstileSiteKey,
      shopOrigin: environment.shopOrigin,
      launcher: ref.watch(externalLauncherProvider),
    ),
    now: ref.watch(clockProvider),
  );
  ref.onDispose(check.dispose);
  return check;
});

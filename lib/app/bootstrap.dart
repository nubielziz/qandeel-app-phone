import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/antibot/turnstile_providers.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/environment.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/storage/json_store.dart';
import 'package:imei_hub/core/storage/secure_store.dart';
import 'package:imei_hub/features/checkout/application/checkout_providers.dart';
import 'package:imei_hub/features/notifications/application/notification_feed.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:path_provider/path_provider.dart';

/// Prepares everything the app needs before its first frame: settings, stores, the session and the system's signals.
Future<ProviderContainer> bootstrap({AppEnvironment? environment}) async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = environment ?? AppEnvironment.fromBuild();
  final support = await getApplicationSupportDirectory();
  const secureStore = DeviceSecureStore();
  await forgetSecretsOfAnOldInstall(secureStore, support);

  final container = ProviderContainer(
    // The network layer decides what is tried again, never the providers.
    retry: (_, _) => null,
    overrides: [
      environmentProvider.overrideWithValue(settings),
      secureStoreProvider.overrideWithValue(secureStore),
      jsonStoreProvider.overrideWithValue(FileJsonStore(Directory('${support.path}/public'))),
      humanCheckProvider.overrideWith((ref) => ref.watch(turnstileCheckProvider)),
      if (!settings.isProduction) requestLogProvider.overrideWithValue(debugPrint),
    ],
  );
  AppLifecycleListener(
    onStateChange: (state) {
      // `inactive` also happens under a system dialog or the payment tab: only a hidden app counts as away.
      final active = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
      container.read(appActiveProvider.notifier).report(active: active);
    },
    onExitRequested: () async => AppExitResponse.exit,
  );
  container
    ..read(sessionControllerProvider)
    // The one reader of the account's live events: orders and the wallet refresh from it while no inbox is open.
    ..listen(notificationFeedProvider, (_, _) {})
    // A sign-out drops the account's unfinished checkout, whatever is on screen.
    ..listen(unfinishedCheckoutProvider, (_, _) {});
  return container;
}

/// The iOS Keychain outlives the app: a new install would start with the old install's session. A marker file, which goes
/// away with the app, tells a first start.
@visibleForTesting
Future<void> forgetSecretsOfAnOldInstall(SecureStore store, Directory support) async {
  final marker = File('${support.path}/installed');
  if (marker.existsSync()) return;
  try {
    await store.clear();
    await marker.create(recursive: true);
  } on StorageFailure {
    // Without the marker the next start tries again; this one goes on.
  } on FileSystemException {
    // The same for a full disk.
  }
}

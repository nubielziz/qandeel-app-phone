import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/gallery/gallery.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/storage/json_store.dart';
import 'package:material_ui/material_ui.dart';

/// Starts the gallery in place of the app: `flutter run -t lib/app/ui/gallery/main.dart`, with `--profile` to judge the motion.
///
/// `lib/main.dart` never imports it, so nothing of it is in the app.
Future<void> main() async {
  if (kReleaseMode) throw UnsupportedError('The gallery is for debug and profile builds only.');
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(ProviderScope(overrides: [jsonStoreProvider.overrideWithValue(MemoryJsonStore())], child: const GalleryApp()));
}

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/bootstrap.dart';
import 'package:imei_hub/app/ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The app reaches under the system bars, and every page keeps its own distance to them. Awaited, so that the first frame is as
  // tall as the launch screen it takes over from.
  final edgeToEdge = SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final container = await bootstrap();
  await edgeToEdge;
  runApp(UncontrolledProviderScope(container: container, child: const ImeiHubApp()));
}

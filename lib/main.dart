import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/bootstrap.dart';
import 'package:imei_hub/app/ui/app.dart';

Future<void> main() async {
  final container = await bootstrap();
  // The app reaches under the system bars; every page keeps its own distance to them.
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  runApp(UncontrolledProviderScope(container: container, child: const ImeiHubApp()));
}

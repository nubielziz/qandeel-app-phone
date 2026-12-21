import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/bootstrap.dart';

Future<void> main() async {
  final container = await bootstrap();
  // The UI phase replaces the empty box with its app widget. Nothing else here changes.
  runApp(UncontrolledProviderScope(container: container, child: const SizedBox.shrink()));
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The borders around the screens, checked by the imports.
void main() {
  Iterable<File> filesIn(String folder) =>
      Directory(folder).listSync(recursive: true).whereType<File>().where((file) => file.path.endsWith('.dart'));

  List<String> offenders(Iterable<File> files, bool Function(String import) refused) => [
    for (final file in files)
      for (final match in RegExp("^(?:import|export) '([^']+)'", multiLine: true).allMatches(file.readAsStringSync()))
        if (refused(match.group(1)!)) '${file.path} knows ${match.group(1)}',
  ];

  test('nothing below the screens knows Material', () {
    final below = filesIn(
      'lib',
    ).where((file) => file.path.startsWith('lib/core/') || file.path.contains(RegExp('/(domain|data|application)/')));
    expect(below, isNotEmpty);
    expect(offenders(below, (import) => import.startsWith('package:material_ui/')), isEmpty);
  });

  test('the shared parts know no feature', () {
    for (final folder in ['icons', 'launch', 'motion', 'orbit', 'parts', 'theme']) {
      final shared = filesIn('lib/app/ui/$folder');
      expect(shared, isNotEmpty);
      expect(offenders(shared, (import) => import.contains('imei_hub/features/')), isEmpty);
    }
  });

  test('every title is a Heading, whose level Android needs', () {
    final others = filesIn('lib').where((file) => !file.path.endsWith('/parts/heading.dart'));
    expect([
      for (final file in others)
        if (file.readAsStringSync().contains('header: true')) file.path,
    ], isEmpty);
  });

  test('the app itself does not carry the gallery', () {
    final app = filesIn('lib').where((file) => !file.path.startsWith('lib/app/ui/gallery/'));
    expect(app.map((file) => file.path), contains('lib/main.dart'));
    expect(offenders(app, (import) => import.contains('/gallery/')), isEmpty);
  });
}

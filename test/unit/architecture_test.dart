import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The layers of docs/ARCHITECTURE.md, checked by their imports.
void main() {
  final files = [
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>())
      if (file.path.endsWith('.dart') && !file.path.endsWith('.g.dart') && !file.path.endsWith('.freezed.dart')) file,
  ];

  List<String> importsOf(File file) => [
    for (final match in RegExp(r"^import '([^']+)'", multiLine: true).allMatches(file.readAsStringSync()))
      match.group(1)!,
  ];

  List<String> offenders(bool Function(String path) where, bool Function(String path, String import) refused) => [
    for (final file in files)
      if (where(file.path))
        for (final import in importsOf(file))
          if (refused(file.path, import)) '${file.path} imports $import',
  ];

  bool isScreen(String path) =>
      path.startsWith('lib/app/') ||
      path.startsWith('lib/ui/') ||
      path.contains('/presentation/') ||
      path == 'lib/main.dart';

  test('nothing below the UI imports widgets', () {
    final found = offenders(
      (path) => !isScreen(path),
      (_, import) =>
          import.startsWith('package:flutter/') &&
          import != 'package:flutter/foundation.dart' &&
          import != 'package:flutter/services.dart',
    );
    expect(found, isEmpty);
  });

  test('nothing below the UI knows the UI', () {
    final found = offenders(
      (path) => !isScreen(path),
      (_, import) => isScreen(import.replaceFirst('package:imei_hub/', 'lib/')),
    );
    expect(found, isEmpty);
  });

  test('a screen takes everything from the domain and the providers, and shared widgets know no feature', () {
    final found = offenders(
      isScreen,
      (path, import) =>
          import.contains('imei_hub/features/') && (import.contains('/data/') || path.startsWith('lib/ui/')),
    );
    expect(found, isEmpty);
  });

  test('domain is pure Dart: no Riverpod, no HTTP, no plugins, no data or application layer', () {
    const allowed = [
      'dart:async',
      'dart:convert',
      'dart:math',
      'dart:typed_data',
      'package:meta/',
      'package:freezed_annotation/',
      'package:imei_hub/core/error/',
      'package:imei_hub/core/files/file_types.dart',
      'package:imei_hub/core/format/',
      'package:imei_hub/core/idempotency/',
      'package:imei_hub/core/json/',
      'package:imei_hub/core/links/',
      'package:imei_hub/core/live/live_events.dart',
      'package:imei_hub/core/money/',
      'package:imei_hub/core/network/query.dart',
      'package:imei_hub/core/network/request_cancellation.dart',
      'package:imei_hub/core/paging/page.dart',
      'package:imei_hub/core/session/account_',
      'package:imei_hub/core/cache/cached_resource.dart',
      'package:imei_hub/core/validation/',
    ];
    final found = offenders(
      (path) => path.contains('/domain/'),
      (_, import) =>
          !allowed.any(import.startsWith) && !RegExp('^package:imei_hub/features/[a-z_]+/domain/').hasMatch(import),
    );
    expect(found, isEmpty);
  });

  test('data does not know the application layer', () {
    expect(offenders((path) => path.contains('/data/'), (_, import) => import.contains('/application/')), isEmpty);
  });

  test('a feature uses another feature only through its domain or its providers', () {
    String? featureOf(String path) => RegExp('features/([a-z_]+)/').firstMatch(path)?.group(1);
    final found = offenders(
      (path) => path.startsWith('lib/features/'),
      (path, import) => featureOf(import) != null && featureOf(import) != featureOf(path) && import.contains('/data/'),
    );
    expect(found, isEmpty);
  });

  test('core does not know the features', () {
    expect(offenders((path) => path.startsWith('lib/core/'), (_, i) => i.contains('imei_hub/features/')), isEmpty);
  });

  test('Dio stays inside the network folder', () {
    expect(
      offenders((path) => !path.startsWith('lib/core/network/'), (_, import) => import.startsWith('package:dio')),
      isEmpty,
    );
  });

  // Only inside the decoder of a call does a wrong time or amount of an answer become a failure.
  test('an answer becomes a domain object inside the decoder', () {
    final bare = RegExp(r'decode(?:Item)?: (?:object|listOf)\(.*');
    final found = [
      for (final file in files)
        for (final match in bare.allMatches(file.readAsStringSync()))
          if (file.path.contains('/data/')) '${file.path}: ${match[0]}',
    ];
    expect(found, isEmpty);
  });

  // Riverpod keeps the value of an asynchronous provider when it builds again, so the data of an account would outlive a
  // sign-out. `RefreshableNotifier` and `PagedNotifier` start empty.
  test('nothing of an account is kept in an asynchronous provider', () {
    final ofAnAccount = RegExp(r'\.(watchAccountScope|watchFamily)\(');
    final asynchronous = RegExp(r'(Async|Stream|Cached)Notifier<|\b(Future|Stream)Provider');
    final found = [
      for (final file in files)
        for (final declaration in file.readAsStringSync().split(
          RegExp(r'\n(?=(?:final|abstract|class|extension|sealed) )'),
        ))
          if (ofAnAccount.hasMatch(declaration) && asynchronous.hasMatch(declaration))
            '${file.path}: ${declaration.split('\n').first}',
    ];
    expect(found, isEmpty);
  });
}

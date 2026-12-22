import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/links/media_path.dart';

import '../support/contract.dart';

/// The app asks only for what the contract has, and uses all of it.
void main() {
  // A path is written in full. It stands right behind its method, or in the choice between the two account families.
  final call = RegExp(
    r'(?:WriteMethod\.(?<write>\w+),\s*|\.(?<read>get|list|download|events|upload)(?:<[^(]*>)?\(\s*)?'
    r"'(?<path>/(?:client|store/v1)/[^'\n]*)'",
  );
  final inserted = RegExp(r'\$\{(?:[^{}]|\{[^{}]*\})*\}|\$\w+');

  final calls = [
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>())
      if (file.path.endsWith('.dart'))
        for (final match in call.allMatches(file.readAsStringSync()))
          (
            method: switch (match.namedGroup('read')) {
              'upload' => 'POST',
              null => match.namedGroup('write')?.toUpperCase(),
              _ => 'GET',
            },
            path: match.namedGroup('path')!.replaceAll(inserted, '1').split('?').first,
          ),
  ];

  /// The routes a call can mean: one when its method is known.
  Iterable<ContractRoute> routesOf(({String? method, String path}) call) => {
    for (final method in call.method == null ? const ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'] : [call.method!])
      ?findRoute(method, call.path),
  };

  test('every address in the code is a route of the contract', () {
    expect([
      for (final call in calls)
        if (routesOf(call).isEmpty) call,
    ], isEmpty);
  });

  test('every route of the contract is used', () {
    final used = calls.expand(routesOf).toSet();
    expect([
      for (final route in contractRoutes)
        // The API itself gives the addresses of its pictures.
        if (!used.contains(route) && mediaPath(route.path.replaceAll('{name}', 'picture.webp')) == null)
          '${route.method} ${route.path}',
    ], isEmpty);
  });
}

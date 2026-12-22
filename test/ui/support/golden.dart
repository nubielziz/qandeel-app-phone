import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Compares a screen with its stored picture in `test/ui/goldens`.
///
/// Linux and Windows smooth the edges of letters a little differently, so a pixel counts only when it is clearly another colour, and
/// a few of them are allowed. A part that moved, grew or changed its colour is far above that.
Future<void> expectScreenshot(WidgetTester tester, Finder finder, String name) async {
  final previous = goldenFileComparator;
  goldenFileComparator = _ScreenshotComparator(Uri.directory('${Directory.current.path}/test/ui/'));
  addTearDown(() => goldenFileComparator = previous);
  await expectLater(finder, matchesGoldenFile('goldens/$name.png'));
}

/// Takes the picture of the whole app as it is now, with real shadows where a test normally draws hard edges.
Future<void> shoot(WidgetTester tester, String name) async {
  debugDisableShadows = false;
  try {
    for (final object in tester.allRenderObjects) {
      object.markNeedsPaint();
    }
    await tester.pump();
    await expectScreenshot(tester, find.byType(MaterialApp), name);
  } finally {
    debugDisableShadows = true;
  }
}

class _ScreenshotComparator extends LocalFileComparator {
  _ScreenshotComparator(Uri folder) : super(folder.resolve('screenshots_test.dart'));

  static const _clearlyOther = 60;
  static const _allowed = 0.004;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final stored = File.fromUri(basedir.resolveUri(golden));
    if (!stored.existsSync()) return super.compare(imageBytes, golden);
    final (now, before) = (await _pixels(imageBytes), await _pixels(await stored.readAsBytes()));
    if (now.lengthInBytes == before.lengthInBytes) {
      var other = 0;
      for (var i = 0; i < now.lengthInBytes; i += 4) {
        for (var channel = 0; channel < 3; channel++) {
          if ((now.getUint8(i + channel) - before.getUint8(i + channel)).abs() > _clearlyOther) {
            other++;
            break;
          }
        }
      }
      if (other / (now.lengthInBytes / 4) <= _allowed) return true;
    }
    // Fails with Flutter's own report and pictures of the difference.
    return super.compare(imageBytes, golden);
  }

  static Future<ByteData> _pixels(Uint8List png) async {
    final codec = await ui.instantiateImageCodec(png);
    final image = (await codec.getNextFrame()).image;
    return (await image.toByteData())!;
  }
}

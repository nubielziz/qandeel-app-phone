import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/media_image.dart';

const _paths = MethodChannel('plugins.flutter.io/path_provider');

void main() {
  late Directory cache;
  late HttpServer server;
  late List<int> picture;
  late List<String> asked;
  late int status;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // The tests answer here themselves.
    HttpOverrides.global = null;
    picture = await File('assets/images/flags/jo.webp').readAsBytes();
    cache = await Directory.systemTemp.createTemp('media');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      _paths,
      (_) async => cache.path,
    );
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      asked.add(request.uri.path);
      request.response.statusCode = status;
      request.response.add(picture);
      await request.response.close();
    });
  });
  tearDownAll(() async {
    await server.close(force: true);
    await cache.delete(recursive: true);
  });
  setUp(() {
    asked = [];
    status = 200;
    imageCache.clear();
  });

  MediaImage at(String name) => MediaImage(Uri.parse('http://127.0.0.1:${server.port}/store/v1/media/$name'));
  File copyOf(String name) => File('${cache.path}/media/$name');

  Future<bool> loads(MediaImage image) {
    final done = Completer<bool>();
    final stream = image.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    void end({required bool loaded}) {
      stream.removeListener(listener);
      done.complete(loaded);
    }

    stream.addListener(
      listener = ImageStreamListener((_, _) => end(loaded: true), onError: (_, _) => end(loaded: false)),
    );
    return done.future;
  }

  bool isKept(String name) => copyOf(name).existsSync() && listEquals(copyOf(name).readAsBytesSync(), picture);

  /// The copy is written after the picture is shown.
  Future<void> expectKept(String name) async {
    for (var i = 0; i < 500 && !isKept(name); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(isKept(name), isTrue);
  }

  test('a picture is asked for once, then read from the phone', () async {
    expect(await loads(at('a.webp')), isTrue);
    await expectKept('a.webp');
    imageCache.clear();
    expect(await loads(at('a.webp')), isTrue);
    expect(asked, ['/store/v1/media/a.webp']);
  });

  test('a damaged copy is replaced', () async {
    copyOf('b.webp')
      ..createSync(recursive: true)
      ..writeAsStringSync('half');
    expect(await loads(at('b.webp')), isTrue);
    await expectKept('b.webp');
    expect(asked, hasLength(1));
  });

  test('one that is refused keeps nothing, and the next look tries again', () async {
    status = 404;
    expect(await loads(at('c.webp')), isFalse);
    expect(copyOf('c.webp').existsSync(), isFalse);
    status = 200;
    expect(await loads(at('c.webp')), isTrue);
    await expectKept('c.webp');
    expect(asked, hasLength(2));
  });

  test('two addresses are two pictures', () {
    expect(at('a.webp'), at('a.webp'));
    expect(at('a.webp'), isNot(at('b.webp')));
  });
}

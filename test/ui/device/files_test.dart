import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/files.dart';
import 'package:imei_hub/app/ui/device/file_choice.dart';
import 'package:imei_hub/app/ui/device/phone_channel.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:material_ui/material_ui.dart';

import '../common/helpers.dart';
import '../support/live.dart';
import '../support/pump.dart';

final _file = DownloadedFile(name: 'invoice-1042.pdf', mimeType: 'application/pdf', bytes: Uint8List.fromList([1, 2]));

UploadFile _upload(String name) => UploadFile(name: name, mimeType: 'image/jpeg', bytes: Uint8List(3));

/// A page whose one button runs [action].
Widget _page(Future<void> Function(BuildContext context, WidgetRef ref) action) =>
    Consumer(builder: (_, ref, _) => openerPage((context) => action(context, ref)));

void main() {
  setUpAll(loadAppFont);

  group('saving a file', () {
    Future<void> save(LiveScreen screen) async {
      await screen.show(_page((context, ref) => saveFile(context, ref, _file)));
      await screen.tap(find.text('Open'));
    }

    testScreen('says so, and opens it in the app for it', (screen) async {
      await save(screen);
      expect(screen.phone.saved.single, same(_file));
      expect(find.text('File saved'), findsOneWidget);
      await screen.tap(find.text('Open').last);
      expect(screen.phone.opened.single, (
        address: 'content://files/1',
        name: 'invoice-1042.pdf',
        mimeType: 'application/pdf',
      ));
      expect(find.byType(Notice), findsNothing);
    });

    testScreen('tells when no app opens it', (screen) async {
      screen.phone.opensFiles = false;
      await save(screen);
      await screen.tap(find.text('Open').last);
      expect(find.text('No app on this phone opens this file.'), findsOneWidget);
    });

    testScreen('closed without a place it says nothing', (screen) async {
      screen.phone.savesFiles = false;
      await save(screen);
      expect(find.byType(Notice), findsNothing);
    });

    testScreen('that fails says what helps', (screen) async {
      final felt = recordHaptics(screen.tester);
      screen.phone.fails = true;
      await save(screen);
      expect(find.text('The file could not be saved. Check the free space and try again.'), findsOneWidget);
      expect(felt, [refused]);
    });

    testScreen('answers also when its page is gone by then', (screen) async {
      final shown = ValueNotifier(true);
      await screen.show(
        changing(shown, (on) => on ? _page((context, ref) => saveFile(context, ref, _file)) : const Text('elsewhere')),
      );
      await screen.tester.tap(find.text('Open'));
      shown.value = false;
      await screen.pass();
      expect(find.text('elsewhere'), findsOneWidget);
      expect(find.text('File saved'), findsOneWidget);
    });
  });

  group('copying', () {
    testScreen('a text says so; a secret stays out of the preview of the phone', (screen) async {
      final copied = <Object?>[];
      final messenger = screen.tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') copied.add(call.arguments);
          return null;
        });
      addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
      var secret = false;
      await screen.show(
        _page(
          (context, ref) => copyText(context, ref, 'G-1042', secret: secret, done: secret ? 'Code copied' : 'Copied'),
        ),
      );
      await screen.tap(find.text('Open'));
      expect(copied, [
        {'text': 'G-1042'},
      ]);
      expect(find.text('Copied'), findsOneWidget);
      secret = true;
      await screen.tap(find.text('Open'));
      expect(copied, hasLength(1));
      expect(screen.phone.secrets, ['G-1042']);
      expect(find.text('Code copied'), findsOneWidget);
    });
  });

  group('choosing files', () {
    late List<List<UploadFile>> answers;
    setUp(() => answers = []);

    Future<void> choose(LiveScreen screen, String from, {bool several = false}) async {
      await screen.show(_page((context, ref) async => answers.add(await chooseFiles(context, ref, several: several))));
      await screen.tap(find.text('Open'));
      await screen.pass();
      await screen.tap(find.text(from));
      await screen.pass();
      expect(find.byType(SheetMessage), findsNothing);
    }

    testScreen('from the camera, the gallery and the files', (screen) async {
      final photo = screen.files.photo = _upload('photo.jpg');
      screen.files.files = [_upload('a.jpg'), _upload('b.jpg')];
      await choose(screen, 'Take a photo');
      await choose(screen, 'Choose a picture');
      await choose(screen, 'Choose a file', several: true);
      expect(answers, [
        [photo],
        [photo],
        screen.files.files,
      ]);
      expect(find.byType(Notice), findsNothing);
    });

    testScreen('closed at the camera or beside the sheet it brings none', (screen) async {
      await choose(screen, 'Take a photo');
      expect(answers.single, isEmpty);
      await screen.tap(find.text('Open'));
      await screen.pass();
      await screen.tester.tapAt(const Offset(200, 60));
      await screen.pass(1000);
      expect(find.byType(SheetMessage), findsNothing);
      expect(answers, [isEmpty, isEmpty]);
      expect(find.byType(Notice), findsNothing);
    });

    testScreen('a refused camera leads to the settings', (screen) async {
      screen.files.failure = const ChoiceFailure(ChoiceProblem.cameraRefused);
      await choose(screen, 'Take a photo');
      expect(answers.single, isEmpty);
      expect(find.text('IMEI-HUB may not use the camera.'), findsOneWidget);
      await screen.tap(find.text('Settings'));
      expect(screen.phone.settingsOpened, 1);
    });

    testScreen('one that cannot be read asks for another', (screen) async {
      screen.files.failure = const ChoiceFailure(ChoiceProblem.unreadable);
      await choose(screen, 'Choose a file');
      expect(answers.single, isEmpty);
      expect(find.text('This file could not be read. Choose another one.'), findsOneWidget);
    });
  });

  group('what Android is asked for', () {
    late List<MethodCall> calls;
    Object? Function(MethodCall call) answer = (_) => null;

    void listenTo(String channel) {
      calls = [];
      final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(MethodChannel(channel), (call) async {
        calls.add(call);
        return answer(call);
      });
      addTearDown(() => messenger.setMockMethodCallHandler(MethodChannel(channel), null));
    }

    test('to keep a file, open it, share, copy a secret and open the settings', () async {
      listenTo('com.imeihub.app/phone');
      answer = (call) => switch (call.method) {
        'save' => 'content://1',
        'open' || 'openMailApp' => true,
        _ => null,
      };
      const phone = AndroidPhone();
      final saved = await phone.save(_file);
      expect(saved, (address: 'content://1', name: 'invoice-1042.pdf', mimeType: 'application/pdf'));
      expect(await phone.open(saved!), isTrue);
      expect(await phone.openMailApp(), isTrue);
      await phone.shareText('text');
      await phone.copySecret('secret');
      await phone.hideInRecents(true);
      await phone.openSettings();
      expect(
        [for (final call in calls) call.method],
        ['save', 'open', 'openMailApp', 'shareText', 'copySecret', 'hideInRecents', 'openSettings'],
      );
      expect(calls.first.arguments, {'name': 'invoice-1042.pdf', 'mimeType': 'application/pdf', 'bytes': _file.bytes});
      expect(calls[1].arguments, {'address': 'content://1', 'mimeType': 'application/pdf'});
    });

    test('a closed choice of the place is no file, and a kind nobody knows is any file', () async {
      listenTo('com.imeihub.app/phone');
      answer = (_) => null;
      final saved = await const AndroidPhone().save(DownloadedFile(name: 'x', mimeType: null, bytes: Uint8List(0)));
      expect(saved, isNull);
      expect((calls.single.arguments as Map)['mimeType'], 'application/octet-stream');
      expect(await const AndroidPhone().openMailApp(), isFalse);
    });

    test('the native side has every one of these methods', () {
      final native = File('android/app/src/main/kotlin/com/imeihub/app/MainActivity.kt').readAsStringSync();
      expect(native, contains('com.imeihub.app/phone'));
      for (final method in [
        'save',
        'open',
        'openMailApp',
        'shareText',
        'copySecret',
        'hideInRecents',
        'openSettings',
      ]) {
        expect(native, contains('"$method"'), reason: method);
      }
    });

    group('the camera and the gallery', () {
      late Directory folder;
      setUp(() async {
        folder = await Directory.systemTemp.createTemp('choice');
        listenTo('plugins.flutter.io/image_picker');
      });
      tearDown(() => folder.delete(recursive: true));

      Future<ChoiceProblem?> problemOf(Future<Object?> Function() choose) async {
        try {
          await choose();
          return null;
        } on ChoiceFailure catch (failure) {
          return failure.problem;
        }
      }

      test('give the picture, small enough to send', () async {
        final photo = await File('${folder.path}/photo.jpg').writeAsBytes([7, 8, 9]);
        answer = (_) => photo.path;
        final file = await DeviceFileChoice().takePhoto();
        expect(file!.name, 'photo.jpg');
        expect(file.bytes, [7, 8, 9]);
        expect(calls.single.arguments, containsPair('maxWidth', 2400));
      });

      test('leave nothing of what was picked in the cache of the app', () async {
        final cache = await Directory('${folder.path}/cache').create();
        listenTo('plugins.flutter.io/path_provider');
        final picked = await File('${cache.path}/4f3a9c1e-1b2d-4c5e-8f70-a1b2c3d4e5f6/receipt.jpg')
            .create(recursive: true);
        await File('${cache.path}/scaled_receipt.jpg').create();
        await File('${cache.path}/7b1d0c55-9f10-4b7e-9a53-0d6c1f2e3a4b12345.jpg').create();
        await File('${cache.path}/media/logo').create(recursive: true);
        answer = (call) => call.method.startsWith('getApplicationCache') ? cache.path : picked.path;
        expect((await DeviceFileChoice().takePhoto())!.name, 'receipt.jpg');
        expect([for (final left in cache.listSync()) left.path.split('/').last], ['media']);
      });

      test('give nothing when they were closed', () async {
        answer = (_) => null;
        expect(await DeviceFileChoice().pickPhoto(), isNull);
      });

      test('say whether the camera was refused or the picture cannot be read', () async {
        answer = (_) => throw PlatformException(code: 'camera_access_denied');
        expect(await problemOf(DeviceFileChoice().takePhoto), ChoiceProblem.cameraRefused);
        answer = (_) => throw PlatformException(code: 'no_available_camera');
        expect(await problemOf(DeviceFileChoice().takePhoto), ChoiceProblem.unreadable);
        answer = (_) => '${folder.path}/gone.jpg';
        expect(await problemOf(DeviceFileChoice().pickPhoto), ChoiceProblem.unreadable);
      });

      test('the files are asked for by their kind', () async {
        listenTo('plugins.flutter.io/file_selector');
        final receipt = await File('${folder.path}/receipt.pdf').writeAsBytes([1]);
        answer = (_) => [receipt.path];
        final files = await DeviceFileChoice().pickFiles(mimeTypes: documentKinds, several: true);
        expect(files.single.name, 'receipt.pdf');
        final sent = calls.single.arguments as Map;
        expect(sent['multiple'], isTrue);
        expect(((sent['acceptedTypeGroups'] as List).single as Map)['mimeTypes'], documentKinds);
        answer = (_) => null;
        expect(await DeviceFileChoice().pickFiles(), isEmpty);
      });
    });
  });

  screenPictures(
    'parts_add_file',
    prepare: (_) async {},
    page: () => _page(chooseFiles),
    after: (screen) async => screen.tap(find.text('Open')),
  );
  screenPictures(
    'parts_file_saved',
    prepare: (_) async {},
    page: () => _page((context, ref) => saveFile(context, ref, _file)),
    after: (screen) async => screen.tap(find.text('Open')),
  );
}

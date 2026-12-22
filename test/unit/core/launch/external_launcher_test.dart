import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/launch/external_launcher.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  final address = Uri.parse('https://example.com/');

  void answer(Future<Object?> Function() opened) {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) => opened());
    addTearDown(() => binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
  }

  test('says false, and does not throw, when the platform finds nothing to open the address', () async {
    var asked = 0;
    answer(() async {
      asked++;
      throw PlatformException(code: 'ACTIVITY_NOT_FOUND');
    });

    final launcher = UrlExternalLauncher();
    expect(await launcher.openOutside(address), isFalse);
    // Nothing covers the app, so the next tap asks again.
    expect(await launcher.openInBrowserTab(address), isFalse);
    expect(asked, 2);
  });

  test('two taps open one page, a tap after the return opens it again', () {
    fakeAsync((time) {
      var opened = 0;
      answer(() async {
        opened++;
        return true;
      });

      final launcher = UrlExternalLauncher();
      final answers = <bool>[];
      void tap([Uri? other]) => launcher.openInBrowserTab(other ?? address).then(answers.add).ignore();

      tap();
      time.elapse(const Duration(milliseconds: 500));
      tap();
      time.flushMicrotasks();
      expect(opened, 1);
      tap(Uri.parse('https://example.com/other'));
      time.flushMicrotasks();
      expect(opened, 2);
      time.elapse(const Duration(seconds: 1));
      tap();
      time.flushMicrotasks();
      expect(opened, 3);
      expect(answers, [true, true, true, true]);
      time.elapse(const Duration(seconds: 1));
    });
  });
}

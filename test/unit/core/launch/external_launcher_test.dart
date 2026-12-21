import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/launch/external_launcher.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test('says false, and does not throw, when the platform finds nothing to open the address', () async {
    var asked = 0;
    Future<Object?> refuse(Object? _) async {
      asked++;
      throw PlatformException(code: 'ACTIVITY_NOT_FOUND');
    }

    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, refuse);
    addTearDown(() => binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

    const launcher = UrlExternalLauncher();
    final address = Uri.parse('https://example.com/');
    expect(await launcher.openOutside(address), isFalse);
    expect(await launcher.openInBrowserTab(address), isFalse);
    expect(asked, 2);
  });
}

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/storage/secure_store.dart';

const _channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(_channel, null));

  test('a refusal of the device becomes a failure the app can word', () async {
    final asked = <String>[];
    messenger.setMockMethodCallHandler(_channel, (call) async {
      asked.add(call.method);
      throw PlatformException(code: 'keystore', message: 'the device is locked');
    });
    const store = DeviceSecureStore();
    for (final call in [
      () => store.read('key'),
      () => store.write('key', 'value'),
      () => store.delete('key'),
      store.clear,
    ]) {
      await expectLater(call(), throwsA(isA<StorageFailure>()));
    }
    expect(asked, ['read', 'write', 'delete', 'deleteAll']);
  });
}

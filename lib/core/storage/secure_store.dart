import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:imei_hub/core/error/failure.dart';

/// Small secrets: the session's cookies and the access tokens of guests. Keychain on iOS, Keystore on Android.
///
/// Every call throws a [StorageFailure] when the device refuses.
abstract interface class SecureStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);

  /// Forgets everything.
  Future<void> clear();
}

/// The real store. Items stay on this device and are never part of a backup.
final class DeviceSecureStore implements SecureStore {
  const DeviceSecureStore([
    this._storage = const FlutterSecureStorage(
      iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
    ),
  ]);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _asked(() => _storage.read(key: key));

  @override
  Future<void> write(String key, String value) => _asked(() => _storage.write(key: key, value: value));

  @override
  Future<void> delete(String key) => _asked(() => _storage.delete(key: key));

  @override
  Future<void> clear() => _asked(_storage.deleteAll);

  Future<T> _asked<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on PlatformException {
      throw const StorageFailure();
    }
  }
}

/// A store in memory, for tests.
final class MemorySecureStore implements SecureStore {
  final Map<String, String> values = {};

  /// Makes every call fail, as on a device that is locked.
  bool isLocked = false;

  @override
  Future<String?> read(String key) async => _open[key];

  @override
  Future<void> write(String key, String value) async => _open[key] = value;

  @override
  Future<void> delete(String key) async => _open.remove(key);

  @override
  Future<void> clear() async => _open.clear();

  Map<String, String> get _open => isLocked ? throw const StorageFailure() : values;
}

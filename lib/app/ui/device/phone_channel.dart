import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/files/file_types.dart';

/// What only Android itself can do for a screen. The other side is `MainActivity.kt`.
abstract interface class Phone {
  /// Opens the mail app the person uses, at its start. False when there is none.
  Future<bool> openMailApp();

  /// Hands a text to an app the person chooses.
  Future<void> shareText(String text);

  /// Copies a text the phone must not show in its clipboard preview, such as a licence code or an API key.
  Future<void> copySecret(String text);

  /// Lets the person choose where to keep [file]. The answer opens it again; null when they closed the choice.
  /// Throws a [PlatformException] when it could not be written.
  Future<SavedFile?> save(DownloadedFile file);

  /// Opens a saved file in the app for it. False when the phone has none.
  Future<bool> open(SavedFile file);

  /// Keeps the picture of the open page out of Android's list of recent apps, or shows it there again.
  Future<void> hideInRecents(bool hide);

  /// Opens the page of this app in the phone's settings, where a refused permission can be given.
  Future<void> openSettings();
}

/// A file the person kept on the phone, and how Android calls it.
typedef SavedFile = ({String address, String name, String mimeType});

final class AndroidPhone implements Phone {
  const AndroidPhone();

  static const _channel = MethodChannel('com.imeihub.app/phone');

  @override
  Future<bool> openMailApp() async => await _channel.invokeMethod<bool>('openMailApp') ?? false;

  @override
  Future<void> shareText(String text) => _channel.invokeMethod('shareText', text);

  @override
  Future<void> copySecret(String text) => _channel.invokeMethod('copySecret', text);

  @override
  Future<SavedFile?> save(DownloadedFile file) async {
    final mimeType = file.mimeType ?? 'application/octet-stream';
    final address = await _channel.invokeMethod<String>('save', {
      'name': file.name,
      'mimeType': mimeType,
      'bytes': file.bytes,
    });
    return address == null ? null : (address: address, name: file.name, mimeType: mimeType);
  }

  @override
  Future<bool> open(SavedFile file) async =>
      await _channel.invokeMethod<bool>('open', {'address': file.address, 'mimeType': file.mimeType}) ?? false;

  @override
  Future<void> hideInRecents(bool hide) => _channel.invokeMethod('hideInRecents', hide);

  @override
  Future<void> openSettings() => _channel.invokeMethod('openSettings');
}

final phoneProvider = Provider<Phone>((ref) => const AndroidPhone());

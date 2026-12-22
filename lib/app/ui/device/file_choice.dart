import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:path_provider/path_provider.dart';

/// Why no file came: the camera is not allowed, or the file could not be read.
enum ChoiceProblem { cameraRefused, unreadable }

final class ChoiceFailure implements Exception {
  const ChoiceFailure(this.problem);

  final ChoiceProblem problem;
}

/// Takes files from the person. Every call answers with nothing when the choice was closed, and throws a [ChoiceFailure].
abstract interface class FileChoice {
  /// A new picture from the camera app.
  Future<UploadFile?> takePhoto();

  /// A picture from the gallery. Android's own picker needs no permission.
  Future<UploadFile?> pickPhoto();

  /// Documents or pictures of these kinds. An empty list takes every kind.
  Future<List<UploadFile>> pickFiles({List<String> mimeTypes = const [], bool several = false});
}

final class DeviceFileChoice implements FileChoice {
  DeviceFileChoice();

  final _camera = ImagePicker();

  @override
  Future<UploadFile?> takePhoto() => _photo(ImageSource.camera);

  @override
  Future<UploadFile?> pickPhoto() => _photo(ImageSource.gallery);

  Future<UploadFile?> _photo(ImageSource source) => _guarded(() async {
    // Large enough to read a receipt, small enough for the shop's limits.
    final photo = await _camera.pickImage(source: source, maxWidth: 2400, maxHeight: 2400, imageQuality: 88);
    return photo == null ? null : _read(photo);
  });

  @override
  Future<List<UploadFile>> pickFiles({List<String> mimeTypes = const [], bool several = false}) => _guarded(() async {
    final kinds = [if (mimeTypes.isNotEmpty) XTypeGroup(mimeTypes: mimeTypes)];
    final files = several ? await openFiles(acceptedTypeGroups: kinds) : [?await openFile(acceptedTypeGroups: kinds)];
    return [for (final file in files) await _read(file)];
  });

  static Future<UploadFile> _read(XFile file) async => UploadFile(
    name: file.name,
    // Empty when the app of the file did not say it: the rules of the upload then go by the name.
    mimeType: file.mimeType ?? '',
    bytes: await file.readAsBytes(),
  );

  static Future<T> _guarded<T>(Future<T> Function() choose) async {
    try {
      return await choose();
    } on PlatformException catch (failure) {
      throw ChoiceFailure(
        failure.code == 'camera_access_denied' ? ChoiceProblem.cameraRefused : ChoiceProblem.unreadable,
      );
    } on Exception {
      throw const ChoiceFailure(ChoiceProblem.unreadable);
    } finally {
      await _forgetCopies();
    }
  }

  /// The folders and pictures the pickers leave in the cache of the app.
  static final _copy = RegExp('^(scaled_|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})');

  /// Both pickers copy what they read, and never delete it. A receipt or a document must not stay behind on the phone.
  static Future<void> _forgetCopies() async {
    try {
      await for (final entry in (await getApplicationCacheDirectory()).list()) {
        if (_copy.hasMatch(entry.path.split(Platform.pathSeparator).last)) await entry.delete(recursive: true);
      }
    } on Exception {
      // The next choice tries again, and Android clears the folder when it needs room.
    }
  }
}

final fileChoiceProvider = Provider<FileChoice>((ref) => DeviceFileChoice());

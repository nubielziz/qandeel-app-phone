import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:imei_hub/core/files/file_types.dart';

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

  /// The path of a picture from the gallery, to read a barcode from it.
  Future<String?> pickPhotoPath();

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
  Future<String?> pickPhotoPath() =>
      _guarded(() async => (await _camera.pickImage(source: ImageSource.gallery, requestFullMetadata: false))?.path);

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
    }
  }
}

final fileChoiceProvider = Provider<FileChoice>((ref) => DeviceFileChoice());

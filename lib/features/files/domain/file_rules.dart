import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/validation/field_issue.dart';

const _mib = 1024 * 1024;

const _wrongType = FieldIssue('type');
const _emptyFile = FieldIssue('empty_file');

/// What a request can name as the type of a file: `type/subtype`, without parameters.
final _mediaType = RegExp(r'^[a-z0-9][a-z0-9!#$&^_.+-]{0,60}/[a-z0-9][a-z0-9!#$&^_.+-]{0,100}$');

const _typesOfExtensions = {
  '.pdf': 'application/pdf',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.png': 'image/png',
};

/// What a file is sent for: each use has its own rule.
enum FileUse {
  /// A receipt or an attachment of a message: a PDF, JPEG or PNG of at most 5 MiB.
  document(5 * _mib, FieldIssue('too_large')),

  /// The receipt of a merchant's bank transfer: the same types, at most 25 MiB.
  merchantReceipt(25 * _mib, FieldIssue('too_large_25mb')),

  /// The input file of a merchant's order: any type, at most 25 MiB.
  orderInput(25 * _mib, FieldIssue('too_large_25mb'), takesAnyType: true);

  const FileUse(this.maxBytes, this.tooLarge, {this.takesAnyType = false});

  final int maxBytes;

  /// The issue of a file above [maxBytes].
  final FieldIssue tooLarge;
  final bool takesAnyType;
}

/// Why [file] cannot be sent for [use], or null. The type is judged first, then the size.
FieldIssue? checkFile(UploadFile file, FileUse use) {
  if (!use.takesAnyType && !_typesOfExtensions.containsValue(_mimeType(file))) return _wrongType;
  if (file.size == 0) return _emptyFile;
  if (file.size > use.maxBytes) return use.tooLarge;
  return null;
}

/// [file] with the media type it is sent with: a file the system gave no type takes the one of its extension, and one
/// without a usable type is sent as plain bytes.
UploadFile fileToSend(UploadFile file) {
  final type = _mimeType(file).split(';').first.trim();
  final mimeType = _mediaType.hasMatch(type) ? type : 'application/octet-stream';
  return UploadFile(name: file.name, mimeType: mimeType, bytes: file.bytes);
}

/// The issue of an upload the API refused because of the file itself, or null when the failure is about something else.
FieldIssue? uploadIssue(Failure failure, FileUse use) {
  if (failure is! ApiFailure) return null;
  if (failure.status == 413) return use.tooLarge;
  if (failure.status != 422) return null;
  return switch (failure.field('file')?.code.toLowerCase()) {
    'type' => _wrongType,
    'empty' => _emptyFile,
    'too_large' => use.tooLarge,
    'quota' => const FieldIssue('quota'),
    _ => null,
  };
}

/// The system's type in lower case, else the one of the extension, else empty.
String _mimeType(UploadFile file) {
  if (file.mimeType.isNotEmpty) return file.mimeType.toLowerCase();
  final name = file.name.toLowerCase();
  for (final MapEntry(key: extension, value: type) in _typesOfExtensions.entries) {
    if (name.endsWith(extension)) return type;
  }
  return '';
}

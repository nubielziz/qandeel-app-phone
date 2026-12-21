import 'package:freezed_annotation/freezed_annotation.dart';

part 'stored_file.freezed.dart';

/// A file the API keeps for the account. Its [id] is what an order, a receipt or a message refers to.
@freezed
abstract class StoredFile with _$StoredFile {
  const factory StoredFile({
    required int id,
    required String name,

    /// In bytes.
    required int size,
    required String mimeType,
    required DateTime createdAt,
  }) = _StoredFile;
}

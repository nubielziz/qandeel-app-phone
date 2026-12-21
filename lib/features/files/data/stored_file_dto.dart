import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/files/domain/stored_file.dart';
import 'package:json_annotation/json_annotation.dart';

part 'stored_file_dto.g.dart';

/// The answer of `POST /store/v1/files` and of `POST /client/files`.
@JsonSerializable(createToJson: false)
final class StoredFileDto {
  const StoredFileDto({
    required this.id,
    required this.filename,
    required this.size,
    required this.mime,
    required this.createdAt,
  });

  factory StoredFileDto.fromJson(Json json) => _$StoredFileDtoFromJson(json);

  final int id;
  final String filename;
  final int size;
  final String mime;
  final String createdAt;

  StoredFile toDomain() =>
      StoredFile(id: id, name: filename, size: size, mimeType: mime, createdAt: parseTime(createdAt));
}

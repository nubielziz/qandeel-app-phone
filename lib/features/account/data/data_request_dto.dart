import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/account/domain/data_request.dart';
import 'package:json_annotation/json_annotation.dart';

part 'data_request_dto.g.dart';

/// `POST /store/v1/me/data-export` and `POST /store/v1/me/data-delete`.
@JsonSerializable(createToJson: false)
final class DataRequestDto {
  const DataRequestDto({required this.kind, required this.status, required this.requestedAt, required this.dueAt});

  factory DataRequestDto.fromJson(Json json) => _$DataRequestDtoFromJson(json);

  final String kind;
  final String status;
  final String requestedAt;
  final String dueAt;

  DataRequest toDomain() => DataRequest(
    kind: wireValue(DataRequestKind.values, kind, DataRequestKind.unknown),
    status: wireValue(DataRequestStatus.values, status, DataRequestStatus.unknown),
    requestedAt: parseTime(requestedAt),
    dueAt: parseTime(dueAt),
  );
}

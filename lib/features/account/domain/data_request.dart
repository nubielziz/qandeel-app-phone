import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/json/json.dart';

part 'data_request.freezed.dart';

enum DataRequestKind implements WireEnum {
  export('export'),
  erasure('erasure'),
  unknown('');

  const DataRequestKind(this.wire);

  @override
  final String wire;
}

enum DataRequestStatus implements WireEnum {
  open('open'),
  inProgress('in_progress'),
  completed('completed'),
  rejected('rejected'),
  unknown('');

  const DataRequestStatus(this.wire);

  @override
  final String wire;
}

/// A request about the account's data, which the team answers by hand. Asking again while one waits returns that one.
@freezed
abstract class DataRequest with _$DataRequest {
  const factory DataRequest({
    required DataRequestKind kind,
    required DataRequestStatus status,
    required DateTime requestedAt,

    /// By when the team answers.
    required DateTime dueAt,
  }) = _DataRequest;
}

import 'package:meta/meta.dart';

// What opening a stream returns, so that a repository interface can declare it.
export 'package:imei_hub/core/network/api_client.dart' show ServerEvent;

/// How a live connection stands. `waiting` is a pause before the next try; `stopped` means the API refused the stream for
/// good and nothing is tried until it is started again.
enum LiveStatus { idle, connecting, open, waiting, stopped }

/// Why whatever is on screen must be read again: the stream was opened again, or the API says that events were missed.
enum ReadAgainReason { ready, resync }

/// One event of a live stream that a feature reads: the data is decoded JSON, and its shape is not checked yet.
@immutable
final class LiveStreamEvent {
  const LiveStreamEvent({required this.name, required this.data, this.id});

  final String name;
  final Object? data;

  /// The last event id the stream had sent, or null.
  final String? id;
}

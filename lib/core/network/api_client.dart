import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/network/query.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/page.dart';

/// Turns the decoded JSON of an answer into a value. A cast or format problem becomes an `InvalidResponseFailure`.
typedef Decode<T> = T Function(Object? json);

/// The methods that change something.
enum WriteMethod { post, put, patch, delete }

/// What a write may carry besides its body.
final class WriteOptions {
  const WriteOptions({this.humanToken, this.idempotencyKey, this.onReplay, this.cancellation, this.endsSession = true});

  /// The single-use Turnstile token (`X-Turnstile-Token`) of the six protected routes.
  final String? humanToken;

  /// `Idempotency-Key`, from `IdempotencyKeys`.
  final String? idempotencyKey;

  /// Called before the answer is read when it is the stored one of an earlier request with the same key: nothing was done now.
  final void Function()? onReplay;
  final RequestCancellation? cancellation;

  /// Whether a `401`, `ACCOUNT_SUSPENDED` or `IP_NOT_ALLOWED` means the session is over. False for the sign-in and checkout
  /// routes, where the same codes only refuse that one action (a wrong password, a blocked IMEI).
  final bool endsSession;
}

/// One event of a live stream, as it came: nothing is parsed yet.
final class ServerEvent {
  const ServerEvent({required this.name, required this.data, this.id});

  final String name;
  final String data;

  /// The last event id the stream sent, to resume from.
  final String? id;
}

/// The one door to the API. Paths start with `/client/` or `/store/v1/`; every method throws only a `Failure`.
///
/// What it does for every call: cookies, `Origin`, the CSRF token on writes, time-outs, safe retries of reads, and the
/// translation of refusals. A write is never repeated by itself.
abstract interface class ApiClient {
  /// `GET` one JSON answer.
  Future<T> get<T>(
    String path, {
    required Decode<T> decode,
    Query? query,
    RequestCancellation? cancellation,
    bool endsSession = true,
  });

  /// `GET` a list route: rows from the body, the total from `x-total-count`.
  Future<Page<T>> list<T>(
    String path, {
    required Decode<T> decodeItem,
    Query? query,
    RequestCancellation? cancellation,
  });

  /// A write that answers JSON.
  Future<T> write<T>(
    WriteMethod method,
    String path, {
    required Decode<T> decode,
    Object? body,
    WriteOptions options = const WriteOptions(),
  });

  /// A write without an answer to read (`204`), or whose answer nobody needs.
  Future<void> run(WriteMethod method, String path, {Object? body, WriteOptions options = const WriteOptions()});

  /// `POST` one file as the multipart part `file`.
  Future<T> upload<T>(
    String path,
    UploadFile file, {
    required Decode<T> decode,
    void Function(int sent, int total)? onProgress,
    WriteOptions options = const WriteOptions(),
  });

  /// `GET` a file (CSV, PDF, an attachment). A redirect to the file host is followed without cookies or other headers.
  Future<DownloadedFile> download(
    String path, {
    required String fallbackName,
    Query? query,
    RequestCancellation? cancellation,
  });

  /// Opens a live stream. A refusal is thrown as an `ApiFailure` before the first event; the end of the stream closes it.
  Stream<ServerEvent> events(String path, {Query? query, RequestCancellation? cancellation});
}

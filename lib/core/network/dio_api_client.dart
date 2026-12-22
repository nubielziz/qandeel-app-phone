import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cookie_jar/cookie_jar.dart' show Cookie;
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/links/url_text.dart';
import 'package:imei_hub/core/network/api_client.dart';
import 'package:imei_hub/core/network/problem.dart';
import 'package:imei_hub/core/network/query.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/network/session_cookies.dart';
import 'package:imei_hub/core/network/sse_parser.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/core/session/session_signals.dart';
import 'package:json_annotation/json_annotation.dart' show BadKeyException;

/// The API client on Dio.
final class DioApiClient implements ApiClient {
  DioApiClient({
    required Uri baseUrl,
    required String shopOrigin,
    required this._cookies,
    required this._signals,
    HttpClientAdapter? adapter,
    this._wait = Future.delayed,
    this._log,
  }) : _dio = Dio(
         BaseOptions(
           baseUrl: baseUrl.toString(),
           connectTimeout: const Duration(seconds: 10),
           sendTimeout: const Duration(seconds: 30),
           receiveTimeout: const Duration(seconds: 30),
           // A redirect is followed by hand (see `download`), so our headers never reach another host.
           followRedirects: false,
           validateStatus: (_) => true,
           listFormat: ListFormat.multi,
           headers: {'Origin': shopOrigin, 'Accept': 'application/json'},
         ),
       ),
       _files = Dio(
         BaseOptions(
           connectTimeout: const Duration(seconds: 10),
           receiveTimeout: const Duration(seconds: 60),
           responseType: ResponseType.bytes,
           validateStatus: (_) => true,
         ),
       ) {
    if (adapter != null) {
      _dio.httpClientAdapter = adapter;
      _files.httpClientAdapter = adapter;
    }
    _dio.interceptors.add(_ReadableCookies(_cookies.jar));
  }

  /// Reads that failed on the way or in front of the API are tried again after these waits.
  static const _retryWaits = [Duration(milliseconds: 400), Duration(milliseconds: 1200)];
  static const _retryStatuses = {502, 503, 504};
  static const _endCodes = {ApiCodes.accountSuspended, ApiCodes.ipNotAllowed};

  final Dio _dio;

  /// For the file host: no cookies, no `Origin`, no CSRF token.
  final Dio _files;
  final SessionCookies _cookies;
  final SessionSignals _signals;
  final Future<void> Function(Duration) _wait;
  final void Function(String line)? _log;

  @override
  Future<T> get<T>(
    String path, {
    required Decode<T> decode,
    Query? query,
    RequestCancellation? cancellation,
    bool endsSession = true,
  }) async {
    final response = await _read(path, query: query, cancellation: cancellation, endsSession: endsSession);
    return _decode(response, decode);
  }

  @override
  Future<Page<T>> list<T>(
    String path, {
    required Decode<T> decodeItem,
    Query? query,
    RequestCancellation? cancellation,
  }) async {
    final response = await _read(path, query: query, cancellation: cancellation);
    final items = _decode(response, (json) => [for (final item in json! as List<dynamic>) decodeItem(item)]);
    final total = int.tryParse(response.headers.value('x-total-count') ?? '');
    return Page(items: items, total: total ?? items.length);
  }

  @override
  Future<T> write<T>(
    WriteMethod method,
    String path, {
    required Decode<T> decode,
    Object? body,
    WriteOptions options = const WriteOptions(),
  }) async => _decode(await _write(method, path, body: body, options: options), decode);

  @override
  Future<void> run(WriteMethod method, String path, {Object? body, WriteOptions options = const WriteOptions()}) =>
      _write(method, path, body: body, options: options);

  @override
  Future<T> upload<T>(
    String path,
    UploadFile file, {
    required Decode<T> decode,
    void Function(int sent, int total)? onProgress,
    WriteOptions options = const WriteOptions(),
  }) async {
    final form = FormData.fromMap({
      'file': MultipartFile.fromStream(
        () => _pieces(file.bytes),
        file.size,
        filename: file.name,
        contentType: DioMediaType.parse(file.mimeType),
      ),
    });
    final response = await _write(
      WriteMethod.post,
      path,
      body: form,
      options: options,
      onProgress: onProgress,
      timeout: const Duration(minutes: 5),
    );
    return _decode(response, decode);
  }

  /// The file in pieces, so that the progress follows what the connection takes instead of jumping to the end.
  Stream<Uint8List> _pieces(Uint8List bytes) {
    const size = 64 * 1024;
    return Stream.fromIterable([
      for (var start = 0; start < bytes.length; start += size)
        Uint8List.sublistView(bytes, start, min(start + size, bytes.length)),
    ]);
  }

  @override
  Future<DownloadedFile> download(
    String path, {
    required String fallbackName,
    Query? query,
    RequestCancellation? cancellation,
  }) async {
    var response = await _read(path, query: query, cancellation: cancellation, accept: '*/*', bytes: true);
    final location = response.headers.value('location');
    if (_isRedirect(response.statusCode) && location != null) {
      final target = _dio.options.baseUrl.isEmpty
          ? Uri.parse(location)
          : Uri.parse(_dio.options.baseUrl).resolve(location);
      response = await _send(
        () => _files.getUri<dynamic>(target, cancelToken: _token(cancellation)),
        cancellation: cancellation,
      );
      final status = response.statusCode ?? 0;
      if (status < 200 || status >= 300) throw ApiFailure(status: status, code: 'HTTP_$status');
    }
    return DownloadedFile(
      name: fileNameFrom(response.headers.value('content-disposition')) ?? fallbackName,
      mimeType: response.headers.value('content-type'),
      bytes: Uint8List.fromList(response.data! as List<int>),
    );
  }

  @override
  Stream<ServerEvent> events(String path, {Query? query, RequestCancellation? cancellation}) async* {
    final stamp = await _cookies.csrfToken();
    final response = await _send(
      () => _dio.get<dynamic>(
        path,
        queryParameters: encodeQuery(query),
        cancelToken: _token(cancellation),
        options: Options(
          responseType: ResponseType.stream,
          // Longer than the longest heartbeat gap; the stream client has its own, shorter watchdog.
          receiveTimeout: const Duration(seconds: 60),
          headers: {'Accept': 'text/event-stream', 'Cache-Control': 'no-cache'},
        ),
      ),
      cancellation: cancellation,
    );
    final body = response.data! as ResponseBody;
    if (response.statusCode != 200) {
      final text = await utf8.decodeStream(body.stream).catchError((Object _) => '');
      throw await _refusal(response, text, stamp: stamp, endsSession: true);
    }
    try {
      // Not `yield*`: it hands an error of the body to the listener as it is, past these `catch` clauses.
      await for (final event in parseServerEvents(body.stream)) {
        yield event;
      }
    } on DioException catch (error) {
      throw _connectionFailure(error, cancellation);
    } on Exception {
      // The connection broke inside the answer, or sent bytes that are no text.
      throw const NetworkFailure();
    }
  }

  Future<Response<Object?>> _read(
    String path, {
    Query? query,
    RequestCancellation? cancellation,
    bool endsSession = true,
    String? accept,
    bool bytes = false,
  }) async {
    for (var attempt = 0; ; attempt++) {
      try {
        return await _exchange(
          'GET',
          path,
          query: query,
          cancellation: cancellation,
          endsSession: endsSession,
          headers: {'Accept': ?accept},
          bytes: bytes,
        );
      } on Failure catch (failure) {
        if (attempt >= _retryWaits.length || !_worthRetrying(failure)) rethrow;
        await _wait(_retryWaits[attempt]);
        if (cancellation?.isCancelled ?? false) throw const CancelledFailure();
      }
    }
  }

  bool _worthRetrying(Failure failure) => switch (failure) {
    NetworkFailure() => true,
    // A planned maintenance says when to come back: asking again at once is pointless.
    ApiFailure(:final status, :final retryAfter) => _retryStatuses.contains(status) && retryAfter == null,
    _ => false,
  };

  Future<Response<Object?>> _write(
    WriteMethod method,
    String path, {
    required WriteOptions options,
    Object? body,
    void Function(int sent, int total)? onProgress,
    Duration? timeout,
  }) async {
    final response = await _exchange(
      method.name.toUpperCase(),
      path,
      body: body,
      cancellation: options.cancellation,
      endsSession: options.endsSession,
      onProgress: onProgress,
      timeout: timeout,
      headers: {'X-Turnstile-Token': ?options.humanToken, 'Idempotency-Key': ?options.idempotencyKey},
    );
    if (response.headers.value('idempotency-replayed') == 'true') options.onReplay?.call();
    return response;
  }

  Future<Response<Object?>> _exchange(
    String method,
    String path, {
    required bool endsSession,
    required Map<String, String> headers,
    Query? query,
    Object? body,
    RequestCancellation? cancellation,
    void Function(int sent, int total)? onProgress,
    Duration? timeout,
    bool bytes = false,
  }) async {
    final stamp = await _cookies.csrfToken();
    final watch = Stopwatch()..start();
    final response = await _send(
      // `dynamic` matters: with any other type Dio replaces the response type below by its own choice.
      () => _dio.request<dynamic>(
        path,
        data: body,
        queryParameters: encodeQuery(query),
        cancelToken: _token(cancellation),
        onSendProgress: onProgress,
        options: Options(
          method: method,
          sendTimeout: timeout,
          receiveTimeout: timeout,
          // Plain text for JSON answers: the body is decoded below, where a broken one becomes a typed failure.
          responseType: bytes ? ResponseType.bytes : ResponseType.plain,
          contentType: body == null || body is FormData ? null : Headers.jsonContentType,
          headers: {if (method != 'GET') 'X-CSRF-Token': ?stamp, ...headers},
        ),
      ),
      cancellation: cancellation,
    );
    final status = response.statusCode ?? 0;
    _log?.call('$method ${redactPath(path)} $status ${watch.elapsedMilliseconds}ms ${_requestId(response) ?? ''}');
    if ((status >= 200 && status < 300) || (bytes && _isRedirect(status))) {
      final token = response.headers.value('x-csrf-token');
      // Not the token of a session that ended or was replaced while the answer was on its way.
      if (token != null && stamp == await _cookies.csrfToken()) _cookies.remember(token);
      return response;
    }
    final data = response.data;
    final text = switch (data) {
      final String text => text,
      final List<int> raw => utf8.decode(raw, allowMalformed: true),
      _ => '',
    };
    throw await _refusal(response, text, stamp: stamp, endsSession: endsSession);
  }

  /// The failure of a refused request. When it says that the session is over, the session hears of it, but only if it is still
  /// the session the request was sent with: a late answer must not end a newer sign-in.
  Future<ApiFailure> _refusal(
    Response<Object?> response,
    String body, {
    required String? stamp,
    required bool endsSession,
  }) async {
    final failure = parseProblem(
      status: response.statusCode ?? 0,
      body: body,
      requestId: _requestId(response),
      retryAfter: response.headers.value('retry-after'),
    );
    final over = failure.isUnauthorized || (failure.status == 403 && _endCodes.contains(failure.code));
    if (endsSession && over && stamp != null && stamp == await _cookies.csrfToken()) _signals.end(failure);
    return failure;
  }

  Future<Response<Object?>> _send(
    Future<Response<Object?>> Function() request, {
    required RequestCancellation? cancellation,
  }) async {
    if (cancellation?.isCancelled ?? false) throw const CancelledFailure();
    try {
      return await request();
    } on DioException catch (error) {
      throw _connectionFailure(error, cancellation);
    }
  }

  Failure _connectionFailure(DioException error, RequestCancellation? cancellation) {
    if (cancellation?.isCancelled ?? false) return const CancelledFailure();
    return switch (error.type) {
      DioExceptionType.cancel => const CancelledFailure(),
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout => const NetworkFailure(timedOut: true),
      _ => const NetworkFailure(),
    };
  }

  CancelToken? _token(RequestCancellation? cancellation) {
    if (cancellation == null) return null;
    final token = CancelToken();
    cancellation.onCancel(token.cancel);
    return token;
  }

  T _decode<T>(Response<Object?> response, Decode<T> decode) {
    InvalidResponseFailure invalid(Object error) =>
        InvalidResponseFailure(status: response.statusCode, requestId: _requestId(response), reason: _reason(error));
    try {
      final text = response.data as String? ?? '';
      return decode(text.trim().isEmpty ? null : jsonDecode(text));
    } on FormatException catch (error) {
      throw invalid(error);
      // A key marked as required that is missing. The text names the key and quotes nothing.
    } on BadKeyException catch (error) {
      throw invalid(error);
      // A key that is missing or has another type fails as a TypeError inside the generated `fromJson`.
      // ignore: avoid_catching_errors
    } on TypeError catch (error) {
      throw invalid(error);
    }
  }

  /// A FormatException's text can quote the answer: only its message is kept.
  String _reason(Object error) => error is FormatException ? error.message : error.toString();

  String? _requestId(Response<Object?> response) => response.headers.value('x-request-id');

  bool _isRedirect(int? status) => status == 302 || status == 303 || status == 307;
}

/// Leaves out a cookie that Dart cannot read (quotes, a space, a letter outside ASCII). Browsers take such a cookie of a proxy or
/// a firewall, but the package would give up the whole answer for it, as if the connection was lost.
final class _ReadableCookies extends CookieManager {
  _ReadableCookies(super.cookieJar);

  @override
  Future<void> saveCookies(Response<dynamic> response) async {
    final cookies = [for (final header in response.headers['set-cookie'] ?? const <String>[]) ?_read(header)];
    if (cookies.isEmpty) return;
    await cookieJar.saveFromResponse(response.requestOptions.uri.resolveUri(response.realUri), cookies);
  }

  /// The cookie as the device's record will be read, or null: one that is lost there takes the session beside it along.
  static Cookie? _read(String header) {
    try {
      return Cookie.fromSetCookieValue('${Cookie.fromSetCookieValue(header)}');
    } on Exception {
      return null;
    }
  }
}

/// The file name of a `Content-Disposition` header, or null.
String? fileNameFrom(String? header) {
  if (header == null) return null;
  final star = RegExp(r"filename\*\s*=\s*(?:UTF-8'[^']*')?([^;]+)", caseSensitive: false).firstMatch(header);
  final plain = RegExp(r'filename\s*=\s*"?([^";]+)"?', caseSensitive: false).firstMatch(header);
  var name = plain?.group(1)?.trim();
  if (star != null) name = percentDecoded(star.group(1)!.trim().replaceAll('"', '')) ?? name;
  // Never a path: the name ends up in the device's file system.
  final safe = name?.split(RegExp(r'[/\\]')).last.trim();
  return safe == null || safe.isEmpty || safe == '.' || safe == '..' ? null : safe;
}

/// The routes whose token opens an order, a ticket or a payment without signing in.
final _tokenPath = RegExp('^(/store/v1/(?:orders|tickets|checkout-sessions)/)[^/]+');

/// A path for the log, with its ids and tokens replaced.
String redactPath(String path) => path
    .replaceFirstMapped(_tokenPath, (match) => '${match[1]}:x')
    .split('/')
    .map((part) => RegExp(r'^\d+$').hasMatch(part) || part.length > 24 ? ':x' : part)
    .join('/');

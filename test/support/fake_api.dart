import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'contract.dart';

/// A request the app sent.
final class SentRequest {
  SentRequest(this.method, this.uri, this.headers, this.rawBody);

  final String method;
  final Uri uri;

  /// Names in lower case.
  final Map<String, String> headers;
  final Uint8List rawBody;

  String get path => uri.path;
  Map<String, List<String>> get query => uri.queryParametersAll;

  /// The JSON body, or null.
  Object? get body => rawBody.isEmpty ? null : jsonDecode(utf8.decode(rawBody));

  @override
  String toString() => '$method $uri';
}

/// An answer to give.
final class FakeReply {
  FakeReply(this.status, this.body, [this.headers = const {}]) : stream = null, failure = null;

  /// A live stream: the test adds chunks of text.
  FakeReply.stream(Stream<String> this.stream)
    : status = 200,
      body = null,
      failure = null,
      headers = const {'content-type': 'text/event-stream'};

  /// No answer at all.
  FakeReply.unreachable([this.failure = DioExceptionType.connectionError])
    : status = 0,
      body = null,
      stream = null,
      headers = const {};

  final int status;

  /// Text, bytes, or a value to write as JSON.
  final Object? body;

  /// A value of several lines is the same header several times, as cookies are sent.
  final Map<String, String> headers;
  final Stream<String>? stream;
  final DioExceptionType? failure;
}

typedef ReplyWith = FutureOr<FakeReply> Function(SentRequest request);

/// The API of unit tests: it sits under Dio, so cookies, headers, retries and error parsing are the real ones.
///
/// Every request is checked against the contract: the route exists, its query keys and body keys are declared, and required
/// headers and keys are there. A test therefore fails when the app sends something the real API would refuse.
final class FakeApi implements HttpClientAdapter {
  FakeApi({this.checkContract = true});

  final bool checkContract;
  final List<SentRequest> requests = [];
  final Map<String, List<ReplyWith>> _waiting = {};
  final Map<String, ReplyWith> _last = {};

  /// Answers this route (`GET`, `/client/orders/{id}`). Several calls queue up: each answer is used once, and the last one stays
  /// until there is another.
  void on(String method, String template, ReplyWith reply) => (_waiting['$method $template'] ??= []).add(reply);

  /// Answers with a JSON body (or text) and the route's success status.
  void reply(String method, String template, Object? body, {int? status, Map<String, String> headers = const {}}) {
    final success = status ?? contractRoute(method, template).successStatus;
    on(method, template, (_) => FakeReply(success, body, headers));
  }

  /// Answers with the official example. A list route also gets `x-total-count`.
  void example(String method, String template, {Map<String, String> headers = const {}, int? total}) {
    final body = contractRoute(method, template).example;
    reply(method, template, body, headers: {if (body is List) 'x-total-count': '${total ?? body.length}', ...headers});
  }

  /// Answers with `problem+json`.
  void problem(
    String method,
    String template,
    int status,
    String code, {
    List<({String field, String code})> errors = const [],
    Map<String, Object?> extensions = const {},
    Map<String, String> headers = const {},
  }) =>
      on(method, template, (_) => problemReply(status, code, errors: errors, extensions: extensions, headers: headers));

  /// The requests to one route, oldest first.
  List<SentRequest> sent(String method, String template) => [
    for (final request in requests)
      if (contractRoute(method, template).matches(request.method, request.path) &&
          findRoute(request.method, request.path)?.path == template)
        request,
  ];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final body = BytesBuilder();
    if (requestStream != null) await requestStream.forEach(body.add);
    final request = SentRequest(options.method, options.uri, {
      for (final MapEntry(:key, :value) in options.headers.entries)
        if (value != null) key.toLowerCase(): value.toString(),
    }, body.takeBytes());
    requests.add(request);

    final route = findRoute(request.method, request.path);
    if (checkContract) _check(request, route);
    final key = '${request.method} ${route?.path ?? request.path}';
    if (_waiting[key] case final waiting? when waiting.isNotEmpty) _last[key] = waiting.removeAt(0);
    final handler = _last[key] ?? fail('No answer was prepared for $request');

    final cancelled = Completer<FakeReply>();
    unawaited(
      cancelFuture?.then((_) {
        if (!cancelled.isCompleted) cancelled.complete(FakeReply.unreachable(DioExceptionType.cancel));
      }),
    );
    final reply = await Future.any([Future.sync(() => handler(request)), cancelled.future]);
    if (reply.failure case final type?) throw DioException(requestOptions: options, type: type);
    final headers = {
      if (reply.body is Map || reply.body is List) 'content-type': ['application/json; charset=utf-8'],
      for (final MapEntry(:key, :value) in reply.headers.entries) key.toLowerCase(): value.split('\n'),
    };
    if (reply.stream case final stream?) {
      return ResponseBody(stream.map((text) => Uint8List.fromList(utf8.encode(text))), reply.status, headers: headers);
    }
    final bytes = switch (reply.body) {
      null => Uint8List(0),
      final Uint8List raw => raw,
      final String text => Uint8List.fromList(utf8.encode(text)),
      final json => Uint8List.fromList(utf8.encode(jsonEncode(json))),
    };
    return ResponseBody.fromBytes(bytes, reply.status, headers: headers);
  }

  void _check(SentRequest request, ContractRoute? route) {
    if (request.uri.host == 'files.example') return;
    if (route == null) fail('The contract has no route for $request');
    final undeclared = request.query.keys.toSet().difference(route.parameters('query'));
    expect(undeclared, isEmpty, reason: 'query keys the API would refuse on ${route.method} ${route.path}');
    final missing = route.requiredHeaders.difference(request.headers.keys.toSet());
    expect(missing, isEmpty, reason: 'headers the API requires on ${route.method} ${route.path}');
    expect(
      request.headers['origin'],
      'https://shop.example',
      reason: 'the API refuses a request without the shop origin',
    );

    final schema = route.requestSchema;
    if (schema == null) {
      if (!route.takesFile) expect(request.rawBody, isEmpty, reason: '${route.method} ${route.path} takes no body');
      return;
    }
    final body = request.body;
    if (body == null) return;
    final json = body as Map<String, dynamic>;
    final keys = (schema['properties'] as Map<String, dynamic>?)?.keys.toSet();
    if (keys != null) {
      expect(json.keys.toSet().difference(keys), isEmpty, reason: 'body keys the API would refuse on ${route.path}');
    }
    final needed = ((schema['required'] as List?) ?? const <Object>[]).cast<String>().toSet();
    expect(needed.difference(json.keys.toSet()), isEmpty, reason: 'body keys the API requires on ${route.path}');
  }

  @override
  void close({bool force = false}) {}
}

/// The part of [rows] that a list [request] asks for, with their total.
FakeReply pageOf(List<Object?> rows, SentRequest request) {
  int at(String key) => int.parse(request.query[key]!.single);
  return FakeReply(200, [...rows.take(at('_end')).skip(at('_start'))], {'x-total-count': '${rows.length}'});
}

/// A `problem+json` answer.
FakeReply problemReply(
  int status,
  String code, {
  List<({String field, String code})> errors = const [],
  Map<String, Object?> extensions = const {},
  Map<String, String> headers = const {},
}) => FakeReply(
  status,
  {
    'type': 'about:blank',
    'title': code,
    'status': status,
    'code': code,
    'detail': 'Refused.',
    'requestId': 'req-1',
    if (errors.isNotEmpty)
      'errors': [
        for (final error in errors) {'field': error.field, 'code': error.code, 'message': 'Refused.'},
      ],
    ...extensions,
  },
  {'content-type': 'application/problem+json', ...headers},
);

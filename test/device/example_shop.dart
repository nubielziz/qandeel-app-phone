import 'dart:async';
import 'dart:convert';
import 'dart:io';

typedef _Route = ({String method, String template, RegExp pattern, int status, Object? example});
typedef _Json = Map<String, dynamic>;

/// The API for the app on an emulator: every route answers with the official example of the contract
/// (`test/contract/fixtures`). Only what one merchant needs to sign in, to order and to see the result is kept between two
/// requests.
final class ExampleShop {
  ExampleShop._(this._server, this._routes, this._picture) {
    _server.listen((request) => unawaited(_answer(request)));
  }

  /// Opens on a free [port]. The working directory is the root of the repository.
  static Future<ExampleShop> open() async => ExampleShop._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0), [
    for (final file in Directory('test/contract/fixtures').listSync().whereType<File>())
      _routeOf(jsonDecode(file.readAsStringSync()) as _Json),
  ], File('assets/images/service-imei.webp').readAsBytesSync());

  static const password = 'Example-pass-2026';
  static const slug = 'icloud-clean-lost-check';
  static const service = 'iCloud Clean / Lost Check 📱';
  static const imei = '352905112490861';

  final HttpServer _server;
  final List<_Route> _routes;
  final List<int> _picture;

  /// Every request and the status of its answer.
  final List<String> log = [];

  /// The token of the anti-bot widget that came with the last sign-in.
  String? humanToken;
  _Json? _order;
  final List<HttpResponse> _streams = [];

  int get port => _server.port;

  Future<void> close() => _server.close(force: true);

  /// The supplier has delivered: the order gets its result.
  void complete() {
    final order = _order!;
    order
      ..['status'] = 'completed'
      ..['result'] = {'code': 'Find My: OFF\niCloud status: Clean', 'comment': null, 'fileId': null}
      ..['completedAt'] = DateTime.now().toUtc().toIso8601String()
      ..['canCancel'] = false
      ..['cancelUntil'] = null
      ..['cancelBlocked'] = 'closed'
      ..['canVerify'] = true
      ..['verifyUntil'] = DateTime.now().toUtc().add(const Duration(days: 3)).toIso8601String()
      ..['verifyBlocked'] = null;
  }

  static _Route _routeOf(_Json fixture) {
    final MapEntry(key: status, value: answer) = (fixture['responses'] as _Json).entries.firstWhere(
      (entry) => entry.key.startsWith('2') || entry.key == '302',
    );
    final json = ((answer as _Json)['content'] as _Json?)?['application/json'] as _Json?;
    final path = fixture['path'] as String;
    return (
      method: fixture['method'] as String,
      template: path,
      pattern: RegExp('^${path.split('/').map((s) => s.startsWith('{') ? '[^/]+' : RegExp.escape(s)).join('/')}\$'),
      status: int.parse(status),
      example: json?['example'] ?? ((json?['examples'] as _Json?)?.values.first as _Json?)?['value'],
    );
  }

  Future<void> _answer(HttpRequest request) async {
    final path = request.uri.path;
    final body = await utf8.decodeStream(request);
    final hits = [
      for (final route in _routes)
        if (route.method == request.method && route.pattern.hasMatch(path)) route,
    ]..sort((a, b) => '{'.allMatches(a.template).length.compareTo('{'.allMatches(b.template).length));
    final signedIn = request.cookies.any((cookie) => cookie.name == 'gsm_client_session');
    final response = request.response;
    try {
      if (hits.isEmpty) return await _refuse(response, 404, 'NOT_FOUND');
      final route = hits.first;
      final open = path.startsWith('/store/v1/') && !path.startsWith('/store/v1/me');
      if (!open && !signedIn && path != '/client/auth/sign-in') return await _refuse(response, 401, 'UNAUTHORIZED');
      if (path.endsWith('/stream')) return await _stream(response);
      if (path.startsWith('/store/v1/media/')) {
        response.headers.contentType = ContentType('image', 'webp');
        response.add(_picture);
        return await response.close();
      }
      final json = body.startsWith('{') ? jsonDecode(body) as _Json : const <String, dynamic>{};
      if (path == '/client/auth/sign-in') {
        humanToken = request.headers.value('x-turnstile-token');
        if (json['password'] != password) return await _refuse(response, 401, 'UNAUTHORIZED');
        response.headers
          ..add('set-cookie', 'gsm_client_session=device; Path=/; HttpOnly; SameSite=Lax')
          ..add('set-cookie', 'csrf_token_client=device; Path=/; SameSite=Lax');
      }
      if (path == '/client/auth/logout') {
        response.headers
          ..add('set-cookie', 'gsm_client_session=; Path=/; Max-Age=0')
          ..add('set-cookie', 'csrf_token_client=; Path=/; Max-Age=0');
      }
      final answer = _changed(route, jsonDecode(jsonEncode(route.example)), json);
      if (answer is List) response.headers.set('x-total-count', '${answer.length}');
      response
        ..statusCode = route.status
        ..headers.contentType = ContentType.json;
      if (answer != null) response.write(jsonEncode(answer));
      await response.close();
    } finally {
      log.add('${request.method} ${request.uri} ${response.statusCode}');
    }
  }

  /// The example of a route, with what this shop knows by now.
  Object? _changed(_Route route, Object? example, _Json sent) {
    switch ('${route.method} ${route.template}') {
      case 'GET /client/services':
        return [
          for (final row in example! as List) {...row as _Json, 'id': 1, 'name': service},
        ];
      case 'GET /client/services/{id}':
        return {
          ...example! as _Json,
          'id': 1,
          'name': service,
          'fields': [
            _field('imei', 'IMEI', 'imei', isMain: true),
            _field('model', 'Model', 'select', options: ['iPhone 15', 'iPhone 16', 'iPhone 17']),
            _field('note', 'Note', 'text', isRequired: false),
          ],
          'options': <Object?>[],
        };
      case 'POST /client/orders':
        final answer = example! as _Json;
        _order = {
          ...(answer['orders'] as List).first as _Json,
          'imei': (sent['inputs'] as _Json)['imei'],
          'service': {'id': 1, 'name': service, 'type': 'imei'},
          'createdAt': DateTime.now().toUtc().toIso8601String(),
          'cancelUntil': DateTime.now().toUtc().add(const Duration(minutes: 2)).toIso8601String(),
        };
        return {
          ...answer,
          'orders': [_order],
        };
      case 'GET /client/orders':
        return [?_order, ...example! as List];
      case 'GET /client/orders/{id}':
        return {...example! as _Json, ...?_order, 'answers': <Object?>[]};
      default:
        return _named(example);
    }
  }

  /// Every public service of the examples is the one of this shop.
  static Object? _named(Object? json) => switch (json) {
    final List<dynamic> list => [for (final item in list) _named(item)],
    final _Json map => {
      for (final MapEntry(:key, :value) in map.entries) key: _named(value),
      if (map.containsKey('slug') && map.containsKey('price')) ...{'id': 1, 'slug': slug, 'title': service},
    },
    _ => json,
  };

  static _Json _field(
    String key,
    String label,
    String type, {
    bool isRequired = true,
    bool isMain = false,
    List<String> options = const [],
  }) => {
    'key': key,
    'label': label,
    'fieldType': type,
    'required': isRequired,
    'options': options,
    'regex': '',
    'isMainInput': isMain,
  };

  Future<void> _refuse(HttpResponse response, int status, String code) {
    response
      ..statusCode = status
      ..headers.contentType = ContentType('application', 'problem+json')
      ..write(jsonEncode({'type': 'about:blank', 'title': code, 'status': status, 'code': code}));
    return response.close();
  }

  Future<void> _stream(HttpResponse response) async {
    response
      ..bufferOutput = false
      ..headers.contentType = ContentType('text', 'event-stream')
      ..write('event: ready\ndata: {"resumed":false}\n\n');
    _streams.add(response);
    await response.flush();
  }
}

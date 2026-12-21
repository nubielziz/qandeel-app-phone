// Copies the contract of every user route from the backend's OpenAPI file into `test/contract/fixtures`, one file per route.
// Usage: dart run tool/sync_contract.dart [path to openapi.json]
import 'dart:convert';
import 'dart:io';

const defaultSource = '../backend-supplier-cost/docs/contract/openapi.json';

/// Routes the app never calls: old aliases that are being retired, the redirect of old web addresses, and the link of
/// marketing mails.
const leftOut = {
  'POST /client/auth/login',
  'POST /store/v1/auth/login',
  'POST /store/v1/auth/logout',
  'POST /store/v1/auth/password/forgot',
  'POST /store/v1/auth/password/set',
  'GET /store/v1/legacy-slugs/{kind}/{slug}',
  'POST /store/v1/marketing/unsubscribe/{token}',
};

void main(List<String> arguments) {
  final source = File(arguments.isEmpty ? defaultSource : arguments.first);
  final document = jsonDecode(source.readAsStringSync()) as Map<String, dynamic>;
  final target = Directory('test/contract/fixtures');
  if (target.existsSync()) target.deleteSync(recursive: true);
  target.createSync(recursive: true);

  const encoder = JsonEncoder.withIndent('  ');
  var count = 0;
  (document['paths'] as Map<String, dynamic>).forEach((path, item) {
    if (!path.startsWith('/client/') && !path.startsWith('/store/v1/')) return;
    (item as Map<String, dynamic>).forEach((method, operation) {
      final name = '${method.toUpperCase()} $path';
      if (leftOut.contains(name)) return;
      final route = operation as Map<String, dynamic>;
      File('${target.path}/${fixtureName(method, path)}').writeAsStringSync(
        '${encoder.convert({'method': method.toUpperCase(), 'path': path, 'summary': route['summary'], 'description': route['description'], 'parameters': route['parameters'] ?? <Object>[], 'requestBody': route['requestBody'], 'responses': route['responses']})}\n',
      );
      count++;
    });
  });
  stdout.writeln('$count routes written to ${target.path}');
}

/// `get`, `/client/orders/{id}` → `GET_client_orders_{id}.json`.
String fixtureName(String method, String path) => '${method.toUpperCase()}${path.replaceAll('/', '_')}.json';

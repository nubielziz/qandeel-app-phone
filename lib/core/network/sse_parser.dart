import 'dart:async';
import 'dart:convert';

import 'package:imei_hub/core/network/api_client.dart';

/// Reads a `text/event-stream` body into events, by the rules of the HTML standard (comments and `retry` are ignored; the
/// last id stays until another one comes; an event without data is dropped).
Stream<ServerEvent> parseServerEvents(Stream<List<int>> body) async* {
  String? id;
  var name = '';
  final data = <String>[];
  await for (final line in const LineSplitter().bind(utf8.decoder.bind(body))) {
    if (line.isEmpty) {
      if (data.isNotEmpty) {
        yield ServerEvent(name: name.isEmpty ? 'message' : name, data: data.join('\n'), id: id);
      }
      name = '';
      data.clear();
      continue;
    }
    if (line.startsWith(':')) continue;
    final colon = line.indexOf(':');
    final field = colon < 0 ? line : line.substring(0, colon);
    var value = colon < 0 ? '' : line.substring(colon + 1);
    if (value.startsWith(' ')) value = value.substring(1);
    switch (field) {
      case 'event':
        name = value;
      case 'data':
        data.add(value);
      case 'id':
        if (!value.contains('\u0000')) id = value;
    }
  }
}

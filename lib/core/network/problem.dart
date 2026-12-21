import 'dart:convert';
import 'dart:io';

import 'package:imei_hub/core/error/failure.dart';

const _members = {'type', 'title', 'status', 'code', 'detail', 'errors', 'requestId', 'instance'};

/// The [ApiFailure] of a refused request. Never throws: an answer that is not `problem+json` (a proxy's page) keeps its status.
ApiFailure parseProblem({
  required int status,
  required String body,
  String? requestId,
  String? retryAfter,
  DateTime Function() now = DateTime.now,
}) {
  final json = _object(body);
  final errors = json['errors'];
  return ApiFailure(
    status: status,
    code: _text(json['code']) ?? 'HTTP_$status',
    detail: _text(json['detail']) ?? _text(json['title']),
    fields: [
      if (errors is List)
        for (final error in errors)
          if (error is Map)
            FieldFailure(
              field: _text(error['field']) ?? '',
              code: _text(error['code']) ?? 'invalid',
              message: _text(error['message']) ?? '',
            ),
    ],
    requestId: _text(requestId) ?? _text(json['requestId']),
    retryAfter: parseRetryAfter(retryAfter, now: now),
    extensions: {
      for (final entry in json.entries)
        if (!_members.contains(entry.key)) entry.key: entry.value,
    },
  );
}

/// `Retry-After` as seconds or as an HTTP date.
Duration? parseRetryAfter(String? header, {DateTime Function() now = DateTime.now}) {
  final text = header?.trim();
  if (text == null || text.isEmpty) return null;
  final seconds = int.tryParse(text);
  if (seconds != null) return seconds < 0 ? null : Duration(seconds: seconds);
  try {
    final wait = HttpDate.parse(text).difference(now().toUtc());
    return wait.isNegative ? Duration.zero : wait;
  } on HttpException {
    return null;
  } on FormatException {
    return null;
  }
}

Map<String, Object?> _object(String body) {
  try {
    final json = jsonDecode(body);
    return json is Map<String, dynamic> ? json : const {};
  } on FormatException {
    return const {};
  }
}

String? _text(Object? value) => value is String && value.trim().isNotEmpty ? value.trim() : null;

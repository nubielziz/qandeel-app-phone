import 'package:freezed_annotation/freezed_annotation.dart';

part 'order_result.freezed.dart';

/// What an order delivered.
@freezed
abstract class OrderResult with _$OrderResult {
  const OrderResult._();

  const factory OrderResult({
    required String? code,
    required String? comment,

    /// Only an order of a merchant can have a result file.
    int? fileId,
  }) = _OrderResult;

  /// The codes of [code] when it holds one per line; null when it is one block of text.
  List<String>? get codes => splitCodes(code);
}

const _minCodeLength = 6;
const _maxCodeLength = 128;

/// More codes than this stay one block of text.
const _maxListedCodes = 200;

/// The lines of [text] when it is a list of codes: two or more lines, each a code without white space.
List<String>? splitCodes(String? text) {
  final lines = [
    for (final line in (text ?? '').split(RegExp(r'\r\n|\r|\n')))
      if (line.trim().isNotEmpty) line.trim(),
  ];
  if (lines.length < 2 || lines.length > _maxListedCodes) return null;
  bool isCode(String line) =>
      line.length >= _minCodeLength && line.length <= _maxCodeLength && !line.contains(RegExp(r'\s'));
  return lines.every(isCode) ? lines : null;
}

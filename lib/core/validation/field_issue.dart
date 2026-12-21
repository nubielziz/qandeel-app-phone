import 'package:meta/meta.dart';

/// What is wrong with a typed value: a code that has a sentence of its own and, in a list, the line it is on.
@immutable
final class FieldIssue {
  const FieldIssue(this.code, {this.line});

  final String code;

  /// Counted from 1 among the lines that hold something.
  final int? line;

  @override
  bool operator ==(Object other) => other is FieldIssue && other.code == code && other.line == line;

  @override
  int get hashCode => Object.hash(code, line);

  @override
  String toString() => 'FieldIssue($code, line: $line)';
}

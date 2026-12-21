import 'package:meta/meta.dart';

/// An exact decimal number, for rates and percents (`0.80185000`, `15.0000`). Never a floating number.
@immutable
final class DecimalValue implements Comparable<DecimalValue> {
  const DecimalValue._(this.units, this.scale);

  /// Reads `12`, `-0.5`, `15.0000`. Throws a [FormatException] for anything else.
  factory DecimalValue.parse(String text) {
    final match = _pattern.firstMatch(text.trim());
    if (match == null) throw const FormatException('Not a decimal number');
    final fraction = match.group(3) ?? '';
    final units = BigInt.parse('${match.group(2)}$fraction');
    return DecimalValue._(match.group(1) == '-' ? -units : units, fraction.length);
  }

  static final _pattern = RegExp(r'^(-)?(\d+)(?:\.(\d+))?$');

  /// The value is `units / 10^scale`.
  final BigInt units;
  final int scale;

  bool get isZero => units == BigInt.zero;

  @override
  int compareTo(DecimalValue other) =>
      (units * BigInt.from(10).pow(other.scale)).compareTo(other.units * BigInt.from(10).pow(scale));

  @override
  bool operator ==(Object other) => other is DecimalValue && compareTo(other) == 0;

  @override
  int get hashCode {
    var (u, s) = (units, scale);
    while (s > 0 && u % BigInt.from(10) == BigInt.zero) {
      u = u ~/ BigInt.from(10);
      s--;
    }
    return Object.hash(u, s);
  }

  @override
  String toString() {
    if (scale == 0) return units.toString();
    final digits = units.abs().toString().padLeft(scale + 1, '0');
    final cut = digits.length - scale;
    return '${units.isNegative ? '-' : ''}${digits.substring(0, cut)}.${digits.substring(cut)}';
  }
}

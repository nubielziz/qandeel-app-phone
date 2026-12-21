import 'dart:math';

import 'package:meta/meta.dart';

/// A small coloured word of the staff next to a row or a title (`HOT`).
@immutable
final class ShopLabel {
  const ShopLabel._(this.text, this.color);

  /// The label of these words and this colour, or null when they do not fit: 1 to 16 characters, and `#rrggbb`.
  static ShopLabel? of(String text, String color) {
    final word = text.trim();
    if (word.isEmpty || word.runes.length > 16 || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color)) return null;
    return ShopLabel._(word, color.toLowerCase());
  }

  final String text;

  /// The background: `#rrggbb` in lower case.
  final String color;

  /// Whether the word reads better in black than in white on [color], by the contrast ratio of WCAG.
  bool get isTextBlack {
    double channel(int start) {
      final unit = int.parse(color.substring(start, start + 2), radix: 16) / 255;
      return unit <= 0.03928 ? unit / 12.92 : pow((unit + 0.055) / 1.055, 2.4).toDouble();
    }

    final light = 0.2126 * channel(1) + 0.7152 * channel(3) + 0.0722 * channel(5) + 0.05;
    return light / 0.05 >= 1.05 / light;
  }

  @override
  bool operator ==(Object other) => other is ShopLabel && other.text == text && other.color == color;

  @override
  int get hashCode => Object.hash(text, color);

  @override
  String toString() => 'ShopLabel($text, $color)';
}

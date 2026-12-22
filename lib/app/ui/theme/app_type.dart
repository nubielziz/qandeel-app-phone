import 'package:flutter/widgets.dart';

/// The text sizes of the design. A style carries no colour: the colour comes from the surface the text is on.
abstract final class AppType {
  static const family = 'Inter';

  static const amount = _Inter(60, 64, FontWeight.w800, -0.04, [FontVariation('opsz', 32)]);
  static const amountSmall = _Inter(46, 50, FontWeight.w800, -0.035, [FontVariation('opsz', 32)]);
  static const balance = _Inter(40, 42, FontWeight.w800, -0.035, [FontVariation('opsz', 32)]);
  static const balanceSmall = _Inter(19, 25, FontWeight.w800, -0.02, [FontVariation('opsz', 19)]);
  static const welcome = _Inter(34, 39, FontWeight.w800, -0.035, [FontVariation('opsz', 32)]);
  static const largeTitle = _Inter(32, 36, FontWeight.w800, -0.03, [FontVariation('opsz', 32)]);
  static const tabTitle = _Inter(30, 36, FontWeight.w800, -0.03, [FontVariation('opsz', 30)]);
  static const stageTitle = _Inter(28, 34, FontWeight.w800, -0.03, [FontVariation('opsz', 28)]);
  static const priceLarge = _Inter(26, 30, FontWeight.w800, -0.03, [FontVariation('opsz', 26)]);
  static const title = _Inter(24, 29, FontWeight.w800, -0.03, [FontVariation('opsz', 24)]);
  static const total = _Inter(22, 28, FontWeight.w800, -0.025, [FontVariation('opsz', 22)]);
  static const serviceTitle = _Inter(21, 27, FontWeight.w800, -0.025, [FontVariation('opsz', 21)]);
  static const heading = _Inter(20, 26, FontWeight.w700, -0.02, [FontVariation('opsz', 20)]);
  static const subheading = _Inter(17, 23, FontWeight.w600, -0.01, [FontVariation('opsz', 17)]);
  static const price = _Inter(17, 22, FontWeight.w800, -0.02, [FontVariation('opsz', 17)]);
  static const priceNew = _Inter(18, 22, FontWeight.w800, -0.02, [FontVariation('opsz', 18)]);
  static const buttonLarge = _Inter(17, 23, FontWeight.w700, -0.01, [FontVariation('opsz', 17)]);
  static const button = _Inter(16, 22, FontWeight.w700, -0.01, [FontVariation('opsz', 16)]);
  static const buttonSmall = _Inter(15, 22, FontWeight.w700, -0.01, [FontVariation('opsz', 15)]);
  static const input = _Inter(16, 22, FontWeight.w500, 0, [FontVariation('opsz', 16)]);
  static const body = _Inter(15, 22, FontWeight.w400, 0, [FontVariation('opsz', 15)]);
  static const bodyStrong = _Inter(15, 22, FontWeight.w600, 0, [FontVariation('opsz', 15)]);
  static const cardTitle = _Inter(14, 18, FontWeight.w700, -0.01);
  static const cardTitleLarge = _Inter(15, 19, FontWeight.w700, -0.01, [FontVariation('opsz', 15)]);
  static const segment = _Inter(14, 20, FontWeight.w700, 0);
  static const small = _Inter(13, 19, FontWeight.w400, 0);
  static const smallMedium = _Inter(13, 19, FontWeight.w500, 0);
  static const smallStrong = _Inter(13, 19, FontWeight.w600, 0);
  static const service = _Inter(13, 18, FontWeight.w600, 0);
  static const caption = _Inter(12, 16, FontWeight.w400, 0);
  static const captionStrong = _Inter(12, 16, FontWeight.w600, 0);
  static const tiny = _Inter(11, 14, FontWeight.w600, 0);
  static const label = _Inter(10.5, 14, FontWeight.w800, 0.04);
  static const digit = _Inter(18, 24, FontWeight.w700, 0, [FontVariation('opsz', 18)]);
  static const codeDigit = _Inter(27, 32, FontWeight.w800, 0, [FontVariation('opsz', 27)]);
  static const key = _Inter(25, 30, FontWeight.w600, 0, [FontVariation('opsz', 25)]);
}

/// Inter with the measures of a design tool: line height in pixels, tracking in em, the spare height shared above and below.
final class _Inter extends TextStyle {
  /// [optical] is the size the letters are drawn for, 14 to 32: large ones are narrower. A browser picks it by itself, Flutter has
  /// to be told, and only a list written out can be constant.
  const _Inter(double size, double line, FontWeight weight, double tracking, [List<FontVariation>? optical])
    : super(
        fontVariations: optical,
        inherit: true,
        fontFamily: AppType.family,
        fontSize: size,
        height: line / size,
        fontWeight: weight,
        letterSpacing: tracking * size,
        leadingDistribution: TextLeadingDistribution.even,
      );
}

extension AppTypeVariants on TextStyle {
  /// Digits of one width, for amounts, times and numbers that change or stand under each other.
  TextStyle get tabular => copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
}

extension TextSizeOfContext on BuildContext {
  /// Whether the person chose a text so large that things beside each other have to stand under each other.
  bool get largeText => MediaQuery.textScalerOf(this).scale(10) >= 13;

  /// The height of one line of [style] at the person's text size.
  double lineOf(TextStyle style) => MediaQuery.textScalerOf(this).scale(style.fontSize!) * style.height!;
}

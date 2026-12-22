import 'package:flutter/services.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:material_ui/material_ui.dart';

/// Material's own theme, reduced to what the app takes from Material: pages, text fields and the text selection.
ThemeData appTheme(Brightness brightness) {
  final colors = brightness == Brightness.dark ? AppColors.dark : AppColors.light;
  return ThemeData(
    brightness: brightness,
    fontFamily: AppType.family,
    scaffoldBackgroundColor: colors.page,
    canvasColor: colors.page,
    colorScheme: ColorScheme.fromSeed(
      seedColor: colors.primary,
      brightness: brightness,
      primary: colors.primary,
      onPrimary: AppColors.onPrimary,
      // The page transition paints this behind the page that leaves.
      surface: colors.page,
      onSurface: colors.ink,
      error: colors.danger,
    ),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: colors.primary,
      selectionColor: colors.accent.withValues(alpha: 0.28),
      selectionHandleColor: colors.primary,
    ),
    // Android's own page transition; it follows the finger on a back swipe.
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: PredictiveBackPageTransitionsBuilder()},
    ),
    extensions: [colors],
  );
}

/// The system bars: see-through everywhere, with light signs over dark areas. Without [overDark] the area is as dark as the theme.
///
/// Before Android 10 the app ends above the navigation bar, so that one has to be painted like the [ground] of the page.
SystemUiOverlayStyle systemBars(BuildContext context, {required Color ground, bool? overDark}) {
  final dark = overDark ?? Theme.of(context).brightness == Brightness.dark;
  final signs = dark ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: signs,
    systemNavigationBarColor: MediaQuery.viewPaddingOf(context).bottom == 0 ? ground : Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: signs,
    systemNavigationBarContrastEnforced: false,
    systemStatusBarContrastEnforced: false,
  );
}

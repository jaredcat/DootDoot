import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'colors.dart';
import 'radii.dart';
import 'typography.dart';

abstract final class DootTheme {
  /// Light chrome: dark system-bar icons on a transparent bar.
  static const SystemUiOverlayStyle lightOverlay = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.dark,
    systemNavigationBarDividerColor: Colors.transparent,
  );

  /// Dark chrome: light system-bar icons on a transparent bar.
  static const SystemUiOverlayStyle darkOverlay = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarDividerColor: Colors.transparent,
  );

  /// Brand-blue onboarding is always a dark field, even in light theme.
  static const SystemUiOverlayStyle onBrandOverlay = darkOverlay;

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: DootColors.sea,
      brightness: Brightness.light,
      primary: DootColors.sea,
      onPrimary: Colors.white,
      secondary: DootColors.ink,
      surface: DootColors.cloud,
      error: DootColors.coral,
    );
    final text = DootTypography.textTheme(dark: false);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: DootColors.cloud,
      textTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor: DootColors.cloud.withValues(alpha: 0.92),
        foregroundColor: DootColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
        systemOverlayStyle: lightOverlay,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: DootColors.sea,
        foregroundColor: Colors.white,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DootRadii.md),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: DootColors.inkMuted,
        titleTextStyle: text.titleMedium,
        subtitleTextStyle: text.bodySmall,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DootRadii.md),
          borderSide: const BorderSide(color: DootColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DootRadii.md),
          borderSide: const BorderSide(color: DootColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DootRadii.md),
          borderSide: const BorderSide(color: DootColors.sea, width: 1.5),
        ),
      ),
      dividerTheme: const DividerThemeData(color: DootColors.line, space: 1),
      chipTheme: ChipThemeData(
        backgroundColor: DootColors.foam,
        selectedColor: DootColors.sea.withValues(alpha: 0.15),
        labelStyle: text.labelMedium,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DootRadii.sm),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: DootColors.foam,
        labelTextStyle: WidgetStatePropertyAll(text.labelSmall),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DootRadii.md),
        ),
      ),
    );
  }

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: DootColors.seaSoft,
      brightness: Brightness.dark,
      primary: DootColors.seaSoft,
      onPrimary: DootColors.ink,
      surface: DootColors.darkSurface,
      error: DootColors.coral,
    );
    final text = DootTypography.textTheme(dark: true);
    final line = DootColors.darkInk.withValues(alpha: 0.15);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: DootColors.darkSurface,
      textTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor: DootColors.darkSurface.withValues(alpha: 0.92),
        foregroundColor: DootColors.darkInk,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
        systemOverlayStyle: darkOverlay,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: DootColors.seaSoft,
        foregroundColor: DootColors.ink,
      ),
      cardTheme: CardThemeData(
        color: DootColors.darkCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DootRadii.md),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: DootColors.darkInk.withValues(alpha: 0.75),
        titleTextStyle: text.titleMedium,
        subtitleTextStyle: text.bodySmall,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: DootColors.darkCard,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DootRadii.md),
          borderSide: BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DootRadii.md),
          borderSide: BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DootRadii.md),
          borderSide: const BorderSide(color: DootColors.seaSoft, width: 1.5),
        ),
      ),
      dividerTheme: DividerThemeData(color: line, space: 1),
      chipTheme: ChipThemeData(
        backgroundColor: DootColors.darkCard,
        selectedColor: DootColors.seaSoft.withValues(alpha: 0.25),
        labelStyle: text.labelMedium,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DootRadii.sm),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: DootColors.darkCard,
        indicatorColor: DootColors.seaSoft.withValues(alpha: 0.25),
        labelTextStyle: WidgetStatePropertyAll(text.labelSmall),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: DootColors.darkCard,
        contentTextStyle: text.bodyMedium,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DootRadii.md),
        ),
      ),
    );
  }
}

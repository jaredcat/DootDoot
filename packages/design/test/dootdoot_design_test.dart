import 'package:dootdoot_design/dootdoot_design.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  configureDesignForTests();

  test('light and dark themes build', () {
    expect(DootTheme.light().colorScheme.primary, DootColors.sea);
    expect(DootTheme.dark().brightness, Brightness.dark);
  });

  test('type scale stays readable on phones', () {
    final light = DootTypography.textTheme(dark: false);
    expect(light.bodyLarge?.fontSize, 16);
    expect(light.bodyMedium?.fontSize, 14);
    expect(light.labelSmall?.fontSize, greaterThanOrEqualTo(11));
  });

  test('dark theme covers chips, dividers, and snackbars', () {
    final dark = DootTheme.dark();
    expect(dark.chipTheme.backgroundColor, isNotNull);
    expect(dark.dividerTheme.color, isNotNull);
    expect(dark.snackBarTheme.behavior, SnackBarBehavior.floating);
    expect(dark.listTileTheme.titleTextStyle, isNotNull);
  });

  test('system bars stay transparent with contrasting icons', () {
    expect(
      DootTheme.light().appBarTheme.systemOverlayStyle,
      DootTheme.lightOverlay,
    );
    expect(
      DootTheme.dark().appBarTheme.systemOverlayStyle,
      DootTheme.darkOverlay,
    );
    expect(DootTheme.onBrandOverlay.statusBarIconBrightness, Brightness.light);
  });
}

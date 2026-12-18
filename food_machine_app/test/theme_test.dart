import 'package:flutter_test/flutter_test.dart';
import 'package:food_machine_app/src/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('app theme uses a light palette and readable touch controls', () {
    final theme = buildTheme();
    expect(theme.brightness, Brightness.light);
    expect(
      theme.elevatedButtonTheme.style?.minimumSize?.resolve({})?.height,
      greaterThanOrEqualTo(48),
    );
  });

  test('dark theme uses dark surfaces and a readable foreground', () {
    final light = buildTheme();
    final dark = buildTheme(brightness: Brightness.dark);
    expect(dark.brightness, Brightness.dark);
    expect(dark.scaffoldBackgroundColor, isNot(light.scaffoldBackgroundColor));
    expect(dark.cardTheme.color, isNot(light.cardTheme.color));
    expect(dark.colorScheme.onSurface.computeLuminance(), greaterThan(0.5));
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/zalgps_theme.dart';

void main() {
  test('appearance is independent and unknown values follow OS', () {
    expect(ZalGpsTheme.parse(null), ThemeMode.system);
    expect(ZalGpsTheme.parse('invalid'), ThemeMode.system);
    expect(ZalGpsTheme.parse('system'), ThemeMode.system);
    expect(ZalGpsTheme.parse('light'), ThemeMode.light);
    expect(ZalGpsTheme.parse('dark'), ThemeMode.dark);
  });
  test('both palettes use Material 3 and distinct surface brightness', () {
    final light = ZalGpsTheme.build(Brightness.light);
    final dark = ZalGpsTheme.build(Brightness.dark);
    expect(light.useMaterial3, isTrue);
    expect(dark.useMaterial3, isTrue);
    expect(light.colorScheme.brightness, Brightness.light);
    expect(dark.colorScheme.brightness, Brightness.dark);
    expect(light.scaffoldBackgroundColor, isNot(dark.scaffoldBackgroundColor));
  });
}

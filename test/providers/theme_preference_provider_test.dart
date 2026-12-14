import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_library/providers/theme_preference_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'theme preference loads and persists system, light, and dark choices',
    () async {
      SharedPreferences.setMockInitialValues({
        'smart_library_theme_mode': 'dark',
      });
      final preferences = await SharedPreferences.getInstance();
      final controller = ThemePreferenceController();
      await controller.load();
      expect(controller.themeMode, ThemeMode.dark);
      await controller.setThemeMode(ThemeMode.light);
      expect(
        preferences.getString(ThemePreferenceController.storageKey),
        'light',
      );
      await controller.setThemeMode(ThemeMode.system);
      expect(
        preferences.getString(ThemePreferenceController.storageKey),
        'system',
      );
    },
  );
}

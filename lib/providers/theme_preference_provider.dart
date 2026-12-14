import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemePreferenceController extends ChangeNotifier {
  ThemePreferenceController();

  static const String storageKey = 'smart_library_theme_mode';
  SharedPreferences? _preferences;
  ThemeMode _themeMode = ThemeMode.system;

  ThemeMode get themeMode => _themeMode;

  Future<void> load() async {
    try {
      _preferences ??= await SharedPreferences.getInstance();
      _themeMode = switch (_preferences!.getString(storageKey)) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
    } catch (_) {
      _themeMode = ThemeMode.system;
    }
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    final stored = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    notifyListeners();
    try {
      _preferences ??= await SharedPreferences.getInstance();
      await _preferences!.setString(storageKey, stored);
    } catch (_) {
      // Keep the in-memory choice for this session if local storage is unavailable.
    }
  }
}

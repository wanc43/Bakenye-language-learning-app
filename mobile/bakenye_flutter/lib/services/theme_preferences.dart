import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists the learner's appearance preference across app launches.
class ThemePreferences {
  static const _key = 'bakenye.theme_mode';
  static ThemeMode _mode = ThemeMode.system;

  static ThemeMode get mode => _mode;

  static Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    final saved = preferences.getString(_key);
    _mode = switch (saved) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  static Future<void> setMode(ThemeMode mode) async {
    _mode = mode;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_key, switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    });
  }
}

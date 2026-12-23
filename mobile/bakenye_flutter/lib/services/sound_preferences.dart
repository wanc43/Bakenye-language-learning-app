import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Optional system sound and haptic feedback for lesson interactions.
class SoundPreferences {
  static const _key = 'bakenye.sound_effects_enabled';
  static bool _enabled = true;

  static bool get enabled => _enabled;

  static Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    _enabled = preferences.getBool(_key) ?? true;
  }

  static Future<void> setEnabled(bool value) async {
    _enabled = value;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_key, value);
  }

  static Future<void> correctAnswer() async {
    if (!_enabled) return;
    await SystemSound.play(SystemSoundType.click);
    await HapticFeedback.lightImpact();
  }

  static Future<void> incorrectAnswer() async {
    if (!_enabled) return;
    await SystemSound.play(SystemSoundType.alert);
    await HapticFeedback.mediumImpact();
  }

  static Future<void> achievement() async {
    if (!_enabled) return;
    await SystemSound.play(SystemSoundType.alert);
    await HapticFeedback.heavyImpact();
  }
}

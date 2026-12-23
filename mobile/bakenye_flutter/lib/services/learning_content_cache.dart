import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Stores public course material locally. Learner answers and answer keys are
/// deliberately excluded from this cache.
class LearningContentCache {
  static String _key(String name) => 'bakenye.learning_content.v1.$name';

  static dynamic _removeExpiredMediaTokens(dynamic value) {
    if (value is List) {
      return value.map(_removeExpiredMediaTokens).toList(growable: false);
    }
    if (value is Map) {
      final result = <String, dynamic>{};
      for (final entry in value.entries) {
        final key = entry.key.toString();
        final item = entry.value;
        final isMediaUrl = ['audio_url', 'video_url', 'media_url', 'url'].contains(key);
        final hasToken = item is String &&
            (item.contains('token=') || item.contains('expires='));
        if (isMediaUrl && hasToken) continue;
        result[key] = _removeExpiredMediaTokens(item);
      }
      return result;
    }
    return value;
  }

  static Future<void> save(String name, List<Map<String, dynamic>> rows) async {
    final prefs = await SharedPreferences.getInstance();
    final safeRows = _removeExpiredMediaTokens(rows);
    await prefs.setString(_key(name), jsonEncode({
      'saved_at': DateTime.now().toUtc().toIso8601String(),
      'rows': safeRows,
    }));
  }

  static Future<List<Map<String, dynamic>>?> read(String name) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(name));
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final rows = decoded['rows'] as List<dynamic>;
      return rows.whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList(growable: false);
    } catch (_) {
      await prefs.remove(_key(name));
      return null;
    }
  }
}

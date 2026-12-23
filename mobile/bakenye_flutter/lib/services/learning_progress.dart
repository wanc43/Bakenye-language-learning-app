import 'package:shared_preferences/shared_preferences.dart';

/// Device-local learning progress. Cloud sync is deliberately separate and
/// will be enabled only after the Bakenye Supabase schema and RLS are verified.
class LearningProgress {
  static const _completedKey = 'bakenye.completed_lessons';

  static Future<Set<String>> completedLessonIds() async {
    final preferences = await SharedPreferences.getInstance();
    return (preferences.getStringList(_completedKey) ?? const <String>[]).toSet();
  }

  static Future<bool> isCompleted(String lessonId) async {
    return (await completedLessonIds()).contains(lessonId);
  }

  static Future<void> markCompleted(String lessonId) async {
    final preferences = await SharedPreferences.getInstance();
    final completed = (preferences.getStringList(_completedKey) ?? <String>[]).toSet();
    completed.add(lessonId);
    await preferences.setStringList(_completedKey, completed.toList()..sort());
  }

  static Future<void> clear() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_completedKey);
  }
}

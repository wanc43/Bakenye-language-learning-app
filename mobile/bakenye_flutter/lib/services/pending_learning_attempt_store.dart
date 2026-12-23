import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class PendingLearningAttempt {
  const PendingLearningAttempt({
    required this.lessonId,
    required this.requestId,
    required this.answers,
  });

  final String lessonId;
  final String requestId;
  final Map<String, String> answers;
}

/// Persists only an unconfirmed submission so a retry after an app restart can
/// reuse the same server idempotency key. This is not an offline scoring queue.
class PendingLearningAttemptStore {
  static String _key(String userId, String lessonId) =>
      'bakenye.pending_attempt.$userId.$lessonId';

  static Future<PendingLearningAttempt?> load({
    required String userId,
    required String lessonId,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_key(userId, lessonId));
    if (raw == null) return null;

    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final answers = Map<String, String>.from(
        (decoded['answers'] as Map).map(
          (key, value) => MapEntry(key.toString(), value.toString()),
        ),
      );
      return PendingLearningAttempt(
        lessonId: lessonId,
        requestId: decoded['request_id'] as String,
        answers: answers,
      );
    } catch (_) {
      await preferences.remove(_key(userId, lessonId));
      return null;
    }
  }

  static Future<List<PendingLearningAttempt>> listForUser(String userId) async {
    final preferences = await SharedPreferences.getInstance();
    final prefix = 'bakenye.pending_attempt.$userId.';
    final pending = <PendingLearningAttempt>[];
    for (final key in preferences.getKeys().where((key) => key.startsWith(prefix))) {
      final lessonId = key.substring(prefix.length);
      final item = await load(userId: userId, lessonId: lessonId);
      if (item != null) pending.add(item);
    }
    return pending;
  }

  static Future<void> save({
    required String userId,
    required String lessonId,
    required String requestId,
    required Map<String, String> answers,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _key(userId, lessonId),
      jsonEncode({
        'request_id': requestId,
        'answers': answers,
      }),
    );
  }

  static Future<void> clear({
    required String userId,
    required String lessonId,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_key(userId, lessonId));
  }
}

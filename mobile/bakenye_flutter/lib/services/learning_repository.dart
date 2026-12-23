import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'learning_content_cache.dart';

class MobileLearningCourse {
  const MobileLearningCourse({
    required this.id,
    required this.slug,
    required this.title,
    required this.description,
    required this.level,
  });

  final String id;
  final String slug;
  final String title;
  final String description;
  final String level;

  factory MobileLearningCourse.fromMap(Map<String, dynamic> map) =>
      MobileLearningCourse(
        id: map['id'] as String,
        slug: map['slug'] as String,
        title: map['title'] as String,
        description: (map['description'] as String?) ?? '',
        level: (map['level'] as String?) ?? 'beginner',
      );
}

class MobileLearningLesson {
  const MobileLearningLesson({
    required this.id,
    required this.courseId,
    required this.slug,
    required this.title,
    required this.summary,
    required this.order,
    required this.estimatedMinutes,
    required this.xpReward,
    required this.content,
  });

  final String id;
  final String courseId;
  final String slug;
  final String title;
  final String summary;
  final int order;
  final int estimatedMinutes;
  final int xpReward;
  final List<Map<String, dynamic>> content;

  factory MobileLearningLesson.fromMap(Map<String, dynamic> map) =>
      MobileLearningLesson(
        id: map['id'] as String,
        courseId: map['course_id'] as String,
        slug: map['slug'] as String,
        title: map['title'] as String,
        summary: (map['summary'] as String?) ?? '',
        order: (map['lesson_order'] as num).toInt(),
        estimatedMinutes: (map['estimated_minutes'] as num?)?.toInt() ?? 5,
        xpReward: (map['xp_reward'] as num?)?.toInt() ?? 0,
        content: (map['content'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map((block) => Map<String, dynamic>.from(block))
            .toList(growable: false),
      );
}

class MobileLearningExerciseOption {
  const MobileLearningExerciseOption({required this.id, required this.label});

  final String id;
  final String label;

  factory MobileLearningExerciseOption.fromMap(Map<String, dynamic> map) =>
      MobileLearningExerciseOption(
        id: map['id'] as String,
        label: map['label'] as String,
      );
}

class MobileLearningExercise {
  const MobileLearningExercise({
    required this.id,
    required this.lessonId,
    required this.order,
    required this.type,
    required this.prompt,
    required this.options,
    required this.explanation,
    required this.points,
  });

  final String id;
  final String lessonId;
  final int order;
  final String type;
  final String prompt;
  final List<MobileLearningExerciseOption> options;
  final String explanation;
  final int points;

  factory MobileLearningExercise.fromMap(Map<String, dynamic> map) =>
      MobileLearningExercise(
        id: map['id'] as String,
        lessonId: map['lesson_id'] as String,
        order: (map['exercise_order'] as num).toInt(),
        type: map['exercise_type'] as String,
        prompt: map['prompt'] as String,
        options: (map['options'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map((option) => MobileLearningExerciseOption.fromMap(
                Map<String, dynamic>.from(option)))
            .toList(growable: false),
        explanation: (map['explanation'] as String?) ?? '',
        points: (map['points'] as num?)?.toInt() ?? 1,
      );
}

class MobileLearningProgress {
  const MobileLearningProgress({
    required this.lessonId,
    required this.bestScore,
    required this.attemptsCount,
    required this.xpEarned,
    required this.completedAt,
  });

  final String lessonId;
  final int bestScore;
  final int attemptsCount;
  final int xpEarned;
  final DateTime? completedAt;

  factory MobileLearningProgress.fromMap(Map<String, dynamic> map) =>
      MobileLearningProgress(
        lessonId: map['lesson_id'] as String,
        bestScore: (map['best_score'] as num).toInt(),
        attemptsCount: (map['attempts_count'] as num).toInt(),
        xpEarned: (map['xp_earned'] as num).toInt(),
        completedAt: map['completed_at'] == null
            ? null
            : DateTime.parse(map['completed_at'] as String),
      );
}

class MobileLearningStreak {
  const MobileLearningStreak({
    required this.currentStreak,
    required this.longestStreak,
    required this.activeToday,
    required this.lastActiveDate,
  });

  final int currentStreak;
  final int longestStreak;
  final bool activeToday;
  final DateTime? lastActiveDate;

  factory MobileLearningStreak.fromMap(Map<String, dynamic> map) =>
      MobileLearningStreak(
        currentStreak: (map['current_streak'] as num).toInt(),
        longestStreak: (map['longest_streak'] as num).toInt(),
        activeToday: map['active_today'] as bool,
        lastActiveDate: map['last_active_date'] == null
            ? null
            : DateTime.parse(map['last_active_date'] as String),
      );
}

class MobileLearningAttemptResult {
  const MobileLearningAttemptResult({
    required this.score,
    required this.correctCount,
    required this.questionCount,
    required this.passed,
    required this.xpAwarded,
  });

  final int score;
  final int correctCount;
  final int questionCount;
  final bool passed;
  final int xpAwarded;

  factory MobileLearningAttemptResult.fromMap(Map<String, dynamic> map) =>
      MobileLearningAttemptResult(
        score: (map['score'] as num).toInt(),
        correctCount: (map['correct_count'] as num).toInt(),
        questionCount: (map['question_count'] as num).toInt(),
        passed: map['passed'] as bool,
        xpAwarded: (map['xp_awarded'] as num).toInt(),
      );
}

/// Mobile adapter for the Bakenye learning-engine contract.
/// Answer keys are never selected by the client; scoring stays server-side.
class LearningRepository {
  LearningRepository(this._client);

  final SupabaseClient _client;

  /// Every published exercise must have an answer before the attempt is sent.
  /// The server remains authoritative for scoring and completion.
  static String createRequestId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }

  static bool hasCompleteAnswers(
    List<MobileLearningExercise> exercises,
    Map<String, dynamic> answers,
  ) =>
      exercises.isNotEmpty &&
      exercises.every((exercise) {
        final answer = answers[exercise.id];
        return answer != null && answer.toString().trim().isNotEmpty;
      });

  Future<List<MobileLearningCourse>> getPublishedCourses() async {
    try {
      final rows = await _client
          .from('learning_courses')
          .select('id, slug, title, description, level')
          .eq('status', 'published')
          .order('sort_order')
          .order('title');
      final maps = rows.map((row) => Map<String, dynamic>.from(row)).toList();
      await LearningContentCache.save('courses', maps);
      return maps.map(MobileLearningCourse.fromMap).toList(growable: false);
    } catch (_) {
      final cached = await LearningContentCache.read('courses');
      if (cached != null) {
        return cached.map(MobileLearningCourse.fromMap).toList(growable: false);
      }
      rethrow;
    }
  }

  Future<List<MobileLearningLesson>> getPublishedLessons(String courseId) async {
    final key = 'lessons.$courseId';
    try {
      final rows = await _client
          .from('learning_lessons')
          .select('id, course_id, slug, title, summary, lesson_order, estimated_minutes, xp_reward, content')
          .eq('course_id', courseId)
          .eq('status', 'published')
          .order('lesson_order');
      final maps = rows.map((row) => Map<String, dynamic>.from(row)).toList();
      await LearningContentCache.save(key, maps);
      return maps.map(MobileLearningLesson.fromMap).toList(growable: false);
    } catch (_) {
      final cached = await LearningContentCache.read(key);
      if (cached != null) {
        return cached.map(MobileLearningLesson.fromMap).toList(growable: false);
      }
      rethrow;
    }
  }

  Future<List<MobileLearningExercise>> getPublishedExercises(
      String lessonId) async {
    final key = 'exercises.$lessonId';
    try {
      final rows = await _client
          .from('learning_exercises')
          .select('id, lesson_id, exercise_order, exercise_type, prompt, options, explanation, points')
          .eq('lesson_id', lessonId)
          .order('exercise_order');
      final maps = rows.map((row) => Map<String, dynamic>.from(row)).toList();
      await LearningContentCache.save(key, maps);
      return maps.map(MobileLearningExercise.fromMap).toList(growable: false);
    } catch (_) {
      final cached = await LearningContentCache.read(key);
      if (cached != null) {
        return cached.map(MobileLearningExercise.fromMap).toList(growable: false);
      }
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> getPublishedGameChallenges(
      String lessonId) async {
    final key = 'games.$lessonId';
    try {
      final rows = await _client
          .from('learning_game_challenges')
          .select('id, title, game_type, instructions')
          .eq('lesson_id', lessonId)
          .eq('is_published', true)
          .order('sort_order');
      final maps = rows.map((row) => Map<String, dynamic>.from(row)).toList();
      await LearningContentCache.save(key, maps);
      return maps;
    } catch (_) {
      final cached = await LearningContentCache.read(key);
      if (cached != null) return cached;
      rethrow;
    }
  }

  /// Downloads every published lesson and its learner-visible exercises.
  /// Answer keys are never requested or stored on the device.
  Future<int> downloadCourseForOffline(String courseId) async {
    final lessons = await getPublishedLessons(courseId);
    var exerciseCount = 0;
    for (final lesson in lessons) {
      final exercises = await getPublishedExercises(lesson.id);
      final games = await getPublishedGameChallenges(lesson.id);
      exerciseCount += exercises.length + games.length;
    }
    return lessons.length + exerciseCount;
  }

  Future<List<MobileLearningProgress>> getMyProgress() async {
    if (_client.auth.currentUser == null) {
      throw StateError('Sign in is required to read synced learning progress.');
    }
    final rows = await _client
        .from('learning_progress')
        .select('lesson_id, best_score, attempts_count, xp_earned, completed_at')
        .order('updated_at', ascending: false);
    return rows
        .map((row) => MobileLearningProgress.fromMap(row))
        .toList(growable: false);
  }

  Future<MobileLearningStreak> getMyStreak() async {
    if (_client.auth.currentUser == null) {
      throw StateError('Sign in is required to read your learning streak.');
    }
    final result = await _client.rpc('get_my_learning_streak');
    return MobileLearningStreak.fromMap(
      Map<String, dynamic>.from(result as Map),
    );
  }

  Future<MobileLearningAttemptResult> submitAttempt({
    required String lessonId,
    required Map<String, dynamic> answersByExerciseId,
    required String requestId,
  }) async {
    if (_client.auth.currentUser == null) {
      throw StateError('Sign in is required before submitting an attempt.');
    }
    final result = await _client.rpc('submit_learning_attempt_idempotent', params: {
      'p_lesson_id': lessonId,
      'p_answers': answersByExerciseId,
      'p_request_id': requestId,
    });
    return MobileLearningAttemptResult.fromMap(
      Map<String, dynamic>.from(result as Map),
    );
  }
}

import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

class MobileLearningCourse {
  const MobileLearningCourse({
    required this.id,
    required this.slug,
    required this.title,
    required this.description,
    required this.level,
    required this.reviewStatus,
    required this.isDemo,
  });

  final String id;
  final String slug;
  final String title;
  final String description;
  final String level;
  final String reviewStatus;
  final bool isDemo;

  factory MobileLearningCourse.fromMap(Map<String, dynamic> map) =>
      MobileLearningCourse(
        id: map['id'] as String,
        slug: map['slug'] as String,
        title: map['title'] as String,
        description: (map['description'] as String?) ?? '',
        level: (map['level'] as String?) ?? 'beginner',
        reviewStatus: (map['review_status'] as String?) ?? 'pending',
        isDemo: map['is_demo'] as bool? ?? false,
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
    required this.reviewStatus,
    required this.isDemo,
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
  final String reviewStatus;
  final bool isDemo;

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
        reviewStatus: (map['review_status'] as String?) ?? 'pending',
        isDemo: map['is_demo'] as bool? ?? false,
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
        type: switch (map['exercise_type'] as String) {
          // The published database still contains the legacy name. Normalize
          // it at the repository boundary so every UI uses one canonical type.
          'fill_blank' => 'fill_in_the_blank',
          final type => type,
        },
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
    this.feedback = const {},
  });

  final int score;
  final int correctCount;
  final int questionCount;
  final bool passed;
  final int xpAwarded;
  final Map<String, dynamic> feedback;

  factory MobileLearningAttemptResult.fromMap(Map<String, dynamic> map) =>
      MobileLearningAttemptResult(
        score: (map['score'] as num).toInt(),
        correctCount: (map['correct_count'] as num).toInt(),
        questionCount: (map['question_count'] as num).toInt(),
        passed: map['passed'] as bool,
        xpAwarded: (map['xp_awarded'] as num).toInt(),
        feedback: Map<String, dynamic>.from(map['feedback'] as Map? ?? const {}),
      );
}

/// Mobile adapter for the Bakenye learning-engine contract.
/// Answer keys are never selected by the client; scoring stays server-side.
class LearningRepository {
  LearningRepository(this._client);

  final SupabaseClient _client;

  /// Sentence-construction answer keys use a normalized lowercase string.
  static String normalizeSentenceConstructionAnswer(String answer) =>
      answer.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  /// True when lesson content declares an audio source.
  static bool hasAudioSourceConfigured(
    List<Map<String, dynamic>> content,
  ) =>
      content.any((block) {
        if (block['type'] != 'audio') return false;
        final storagePath = (block['storage_path'] as String? ?? '').trim();
        if (storagePath.isNotEmpty) return true;
        final rawUrl = (block['audio_url'] as String? ?? '').trim();
        final uri = Uri.tryParse(rawUrl);
        return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
      });

  /// Verifies the exact same signed-URL operation used by the audio player.
  /// A configured storage path is not considered playable until Supabase confirms
  /// that the object exists and can be accessed from this client.
  Future<bool> hasPlayableAudioContent(
    List<Map<String, dynamic>> content,
  ) async {
    for (final block in content) {
      if (block['type'] != 'audio') continue;
      final storagePath = (block['storage_path'] as String? ?? '').trim();
      if (storagePath.isNotEmpty) {
        try {
          final signedUrl = await _client.storage
              .from('learning-audio')
              .createSignedUrl(storagePath, 60);
          if (signedUrl.startsWith('https://')) return true;
        } catch (_) {
          // Missing, deleted or inaccessible objects are not playable.
        }
      }
      final rawUrl = (block['audio_url'] as String? ?? '').trim();
      final uri = Uri.tryParse(rawUrl);
      if (uri != null && uri.scheme == 'https' && uri.host.isNotEmpty) {
        return true;
      }
    }
    return false;
  }

  /// Submission is blocked for unknown formats and listening exercises without
  /// playable audio. The database remains authoritative when an attempt is sent.
  static bool canSubmitExercises(
    List<MobileLearningExercise> exercises,
    List<Map<String, dynamic>> lessonContent, {
    bool? audioAvailable,
  }) {
    if (exercises.isEmpty) return false;
    const supportedTypes = {
      'multiple_choice',
      'true_false',
      'fill_in_the_blank',
      'short_answer',
      'sentence_construction',
      'listening',
    };
    if (exercises.any((exercise) => !supportedTypes.contains(exercise.type))) {
      return false;
    }
    final hasListening = exercises.any((exercise) => exercise.type == 'listening');
    return !hasListening || (audioAvailable ?? hasAudioSourceConfigured(lessonContent));
  }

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
    final rows = await _client
        .from('learning_courses')
        .select('id, slug, title, description, level, review_status, is_demo')
        .eq('status', 'published')
        .eq('is_demo', false)
        .order('sort_order')
        .order('title');
    return rows
        .map((row) => MobileLearningCourse.fromMap(row))
        .toList(growable: false);
  }

  Future<List<MobileLearningLesson>> getPublishedLessons(String courseId) async {
    final rows = await _client
        .from('learning_lessons')
        .select('id, course_id, slug, title, summary, lesson_order, estimated_minutes, xp_reward, content, review_status, is_demo')
        .eq('course_id', courseId)
        .eq('status', 'published')
        .eq('is_demo', false)
        .order('lesson_order');
    return rows
        .map((row) => MobileLearningLesson.fromMap(row))
        .toList(growable: false);
  }

  Future<MobileLearningLesson?> getPublishedLessonById(String lessonId) async {
    final row = await _client
        .from('learning_lessons')
        .select('id, course_id, slug, title, summary, lesson_order, estimated_minutes, xp_reward, content, review_status, is_demo')
        .eq('id', lessonId)
        .eq('status', 'published')
        .eq('is_demo', false)
        .maybeSingle();
    return row == null ? null : MobileLearningLesson.fromMap(row);
  }

  Future<List<MobileLearningExercise>> getPublishedExercises(
      String lessonId) async {
    final rows = await _client
        .from('learning_exercises')
        .select('id, lesson_id, exercise_order, exercise_type, prompt, options, explanation, points')
        .eq('lesson_id', lessonId)
        .order('exercise_order');
    return rows
        .map((row) => MobileLearningExercise.fromMap(row))
        .toList(growable: false);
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

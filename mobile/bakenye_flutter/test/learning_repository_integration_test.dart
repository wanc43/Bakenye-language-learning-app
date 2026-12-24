import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:bakenye/services/learning_repository.dart';

void main() {
  const supabaseUrl = 'https://mmkucjtoulveeowyiccv.supabase.co';
  const publishableKey = 'sb_publishable_1m88DEZoueNHd8uxdWBIkQ_94mJU8uN';

  late SupabaseClient client;
  late LearningRepository repository;

  setUpAll(() {
    client = SupabaseClient(supabaseUrl, publishableKey);
    repository = LearningRepository(client);
  });

  test('anonymous Flutter repository reads published courses, lessons and exercises',
      () async {
    final courses = await repository.getPublishedCourses();
    expect(courses, isNotEmpty);

    var lessonCount = 0;
    var exerciseCount = 0;
    for (final course in courses) {
      final lessons = await repository.getPublishedLessons(course.id);
      expect(lessons, isNotEmpty);
      lessonCount += lessons.length;

      for (final lesson in lessons) {
        final exercises = await repository.getPublishedExercises(lesson.id);
        expect(exercises, isNotEmpty);
        exerciseCount += exercises.length;
        for (final exercise in exercises) {
          expect(exercise.options, isNotEmpty);
        }
      }
    }

    expect(lessonCount, greaterThanOrEqualTo(1));
    expect(exerciseCount, greaterThanOrEqualTo(1));
  }, timeout: const Timeout(Duration(seconds: 45)));

  test('beginner bridge course exposes all 25 lessons and practice questions', () async {
    final courses = await repository.getPublishedCourses();
    final course = courses.firstWhere(
      (item) => item.slug == 'learn-lukenye-beginner-bridge',
    );
    final lessons = await repository.getPublishedLessons(course.id);
    expect(lessons, hasLength(25));

    for (final lesson in lessons) {
      final vocabulary = lesson.content
          .where((block) => block['type'] == 'vocabulary')
          .toList(growable: false);
      expect(vocabulary, isNotEmpty);
      for (final entry in vocabulary) {
        expect(entry['reference_language'], 'Luganda');
        if (entry['lukenye_status'] != 'verified') {
          expect(entry['lukenye_text'], 'Awaiting native-speaker verification');
        }
      }
      expect(lesson.content.any((block) => block['type'] == 'image'), isTrue);
      expect(lesson.content.any((block) => block['type'] == 'audio'), isTrue);
    }
    final exerciseGroups = await Future.wait(
      lessons.map((lesson) => repository.getPublishedExercises(lesson.id)),
    );
    expect(exerciseGroups.every((group) => group.length == 1), isTrue);
    expect(
      exerciseGroups.expand((group) => group)
          .every((exercise) => exercise.prompt.contains('Luganda reference check')),
      isTrue,
    );
  }, timeout: const Timeout(Duration(seconds: 45)));

  test('anonymous client cannot read protected answer keys', () async {
    await expectLater(
      client.from('learning_answer_keys').select('exercise_id,correct_answer'),
      throwsA(isA<PostgrestException>()),
    );
  }, timeout: const Timeout(Duration(seconds: 20)));

  test('only approved authentic vocabulary and labelled demo media are public',
      () async {
    final vocabulary = await client
        .from('learning_pronunciation_entries')
        .select('lukenye_text,english_gloss,audio_url,review_status,is_demo')
        .eq('review_status', 'approved')
        .eq('is_demo', false);
    for (final entry in vocabulary) {
      expect(entry['lukenye_text'], isNotEmpty);
      expect(entry['english_gloss'], isNotEmpty);
      expect(entry['audio_url'], startsWith('https://'));
    }

    final media = await client
        .from('learning_media_assets')
        .select('review_status,is_demo,media_url')
        .eq('is_published', true);
    for (final asset in media) {
      final approved = asset['review_status'] == 'approved' &&
          asset['is_demo'] == false &&
          (asset['media_url']?.toString().startsWith('https://') ?? false);
      final placeholder = asset['review_status'] == 'placeholder' &&
          asset['is_demo'] == true;
      expect(approved || placeholder, isTrue);
    }
  }, timeout: const Timeout(Duration(seconds: 30)));
}

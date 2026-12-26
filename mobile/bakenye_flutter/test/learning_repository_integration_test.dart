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

    final lessonGroups = await Future.wait(
      courses.map((course) => repository.getPublishedLessons(course.id)),
    );
    final lessons = lessonGroups.expand((group) => group).toList(growable: false);
    expect(lessons, isNotEmpty);
    final linkedLesson = await repository.getPublishedLessonById(lessons.first.id);
    expect(linkedLesson?.id, lessons.first.id);

    final exerciseGroups = <List<MobileLearningExercise>>[];
    for (var offset = 0; offset < lessons.length; offset += 8) {
      final batch = lessons.skip(offset).take(8);
      exerciseGroups.addAll(await Future.wait(
        batch.map((lesson) => repository.getPublishedExercises(lesson.id)),
      ));
    }
    expect(exerciseGroups.length, lessons.length);
    final lessonsWithoutExercises = [
      for (var index = 0; index < exerciseGroups.length; index++)
        if (exerciseGroups[index].isEmpty) lessons[index].id,
    ];
    expect(
      lessonsWithoutExercises,
      isEmpty,
      reason: 'Published lessons returned without exercises: $lessonsWithoutExercises',
    );
    // Fill-in-the-blank and short-answer exercises use typed input.
    const supportedExerciseTypes = {
      'multiple_choice',
      'true_false',
      'fill_in_the_blank',
      'short_answer',
      'listening',
      'sentence_construction',
    };
    final lessonById = {for (final lesson in lessons) lesson.id: lesson};
    for (final exercise in exerciseGroups.expand((group) => group)) {
      expect(
        supportedExerciseTypes.contains(exercise.type),
        isTrue,
        reason: 'Published exercise ${exercise.id} has unsupported type ${exercise.type}.',
      );
      if (exercise.type == 'listening') {
        final lesson = lessonById[exercise.lessonId]!;
        // Published demo content can intentionally have a listening placeholder.
        // The learner UI must keep submission locked until approved audio exists.
        expect(
          LearningRepository.canSubmitExercises(
            exerciseGroups[lessons.indexWhere((item) => item.id == exercise.lessonId)],
            lesson.content,
            audioAvailable: await repository.hasPlayableAudioContent(lesson.content),
          ),
          await repository.hasPlayableAudioContent(lesson.content),
          reason: 'Listening submission must match the availability of lesson audio.',
        );
      }
      if (exercise.type == 'fill_in_the_blank' ||
          exercise.type == 'short_answer') {
        expect(exercise.options, isEmpty);
      } else {
        expect(exercise.options, isNotEmpty,
            reason: '${exercise.type} must expose selectable options.');
        expect(
          exercise.options.map((option) => option.id).toSet().length,
          exercise.options.length,
          reason: '${exercise.type} must not contain duplicate option IDs.',
        );
      }
    }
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

  test('listening media with a missing storage object is not playable', () async {
    final playable = await repository.hasPlayableAudioContent([
      {
        'type': 'audio',
        'storage_path': 'phase-2-validation/missing-object-should-not-exist.mp3',
      },
    ]);
    expect(playable, isFalse);
  }, timeout: const Timeout(Duration(seconds: 20)));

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


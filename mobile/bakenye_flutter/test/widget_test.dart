import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bakenye/main.dart';
import 'package:bakenye/services/learning_repository.dart';
import 'package:bakenye/services/pending_learning_attempt_store.dart';
import 'package:bakenye/widgets/learning_exercise_card.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Bakenye opens with primary navigation',
      (WidgetTester tester) async {
    await tester.pumpWidget(const BakenyeApp());

    expect(find.text('BAKENYE'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Learn'), findsOneWidget);
    expect(find.text('Explore'), findsOneWidget);
    expect(find.text('Community'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
  });

  testWidgets('Explore and Community open shared media destinations', (WidgetTester tester) async {
    await tester.pumpWidget(const BakenyeApp());

    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();
    expect(find.text('Explore Bakenye heritage.'), findsOneWidget);
    expect(find.text('Explore collections'), findsOneWidget);

    await tester.tap(find.text('Community'));
    await tester.pumpAndSettle();
    expect(find.text('Community spaces'), findsOneWidget);

    final musicLink = find.text('Lukenye Music');
    await tester.ensureVisible(musicLink);
    await tester.tap(musicLink);
    await tester.pumpAndSettle();
    expect(find.text('Lukenye music & song'), findsOneWidget);
  });

  testWidgets('demo catalogue opens and checks a sample lesson locally',
      (WidgetTester tester) async {
    await tester.pumpWidget(const BakenyeApp());

    await tester.tap(find.text('Open Learn Lukenye'));
    await tester.pumpAndSettle();
    expect(find.text('Learn Lukenye'), findsOneWidget);

    await tester.tap(find.text('Open interactive demo courses'));
    await tester.pumpAndSettle();
    expect(find.text('Demo learning catalogue'), findsOneWidget);
    expect(find.text('Getting started with Bakenye'), findsOneWidget);

    await tester.tap(find.text('Getting started with Bakenye'));
    await tester.pumpAndSettle();
    expect(find.text('How to use a learning path'), findsOneWidget);

    await tester.tap(find.text('How to use a learning path'));
    await tester.pumpAndSettle();
    expect(find.textContaining('DEMO CONTENT'), findsOneWidget);

    final demoAnswer = find.text('To check what you understood');
    await tester.scrollUntilVisible(
      demoAnswer,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(demoAnswer, findsOneWidget);
    await tester.tap(demoAnswer);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check answer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Correct. Practice helps learners'), findsOneWidget);
  });

  testWidgets('guest can browse the course and open a lesson',
      (WidgetTester tester) async {
    await tester.pumpWidget(const BakenyeApp());

    await tester.tap(find.text('Learn'));
    await tester.pumpAndSettle();
    expect(find.text('Lukenye foundations'), findsOneWidget);

    await tester.tap(find.text('Lukenye foundations'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to Bakenye'), findsOneWidget);

    await tester.tap(find.text('Welcome to Bakenye'));
    await tester.pumpAndSettle();
    expect(find.text('Quick check'), findsOneWidget);
    expect(find.textContaining('PRODUCT PREVIEW'), findsOneWidget);
  });

  testWidgets('lesson exercise provides immediate answer feedback',
      (WidgetTester tester) async {
    await tester.pumpWidget(const BakenyeApp());

    await tester.tap(find.text('Learn'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lukenye foundations'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Welcome to Bakenye'));
    await tester.pumpAndSettle();

    final correctOption = find.text('Knowledgeable speakers supply and review it');
    await tester.scrollUntilVisible(
      correctOption,
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(correctOption);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check answer'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Correct.'), findsOneWidget);
  });

  testWidgets('profile explains guest access and account availability',
      (WidgetTester tester) async {
    await tester.pumpWidget(const BakenyeApp());

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();

    expect(find.text('Your account'), findsOneWidget);
    expect(find.textContaining('Account sign-in is disabled'), findsOneWidget);
  });

  test('learning repository models map the established database contract', () {
    final progress = MobileLearningProgress.fromMap({
      'lesson_id': 'lesson-1',
      'best_score': 80,
      'attempts_count': 2,
      'xp_earned': 10,
      'completed_at': '2026-12-19T09:00:00Z',
    });
    final result = MobileLearningAttemptResult.fromMap({
      'score': 80,
      'correct_count': 4,
      'question_count': 5,
      'passed': true,
      'xp_awarded': 10,
    });

    expect(progress.lessonId, 'lesson-1');
    expect(progress.bestScore, 80);
    expect(progress.attemptsCount, 2);
    expect(progress.xpEarned, 10);
    expect(progress.completedAt, isNotNull);
    expect(result.passed, isTrue);
    expect(result.xpAwarded, 10);

    final exercise = MobileLearningExercise.fromMap({
      'id': 'exercise-1',
      'lesson_id': 'lesson-1',
      'exercise_order': 1,
      'exercise_type': 'multiple_choice',
      'prompt': 'Choose the verified answer',
      'options': [
        {'id': 'a', 'label': 'Option A'},
        {'id': 'b', 'label': 'Option B'},
      ],
      'explanation': 'Reviewed explanation',
      'points': 2,
    });
    expect(exercise.id, 'exercise-1');
    expect(exercise.options.map((option) => option.id), ['a', 'b']);
    expect(exercise.options.first.label, 'Option A');
    expect(exercise.points, 2);
  });

  test('lesson submission requires an answer for every exercise', () {
    final exercises = [
      MobileLearningExercise.fromMap({
        'id': 'exercise-1',
        'lesson_id': 'lesson-1',
        'exercise_order': 1,
        'exercise_type': 'multiple_choice',
        'prompt': 'Question one',
        'options': [
          {'id': 'a', 'label': 'A'},
          {'id': 'b', 'label': 'B'},
        ],
        'explanation': '',
        'points': 1,
      }),
      MobileLearningExercise.fromMap({
        'id': 'exercise-2',
        'lesson_id': 'lesson-1',
        'exercise_order': 2,
        'exercise_type': 'true_false',
        'prompt': 'Question two',
        'options': [
          {'id': 'true', 'label': 'True'},
          {'id': 'false', 'label': 'False'},
        ],
        'explanation': '',
        'points': 1,
      }),
    ];

    expect(
      LearningRepository.hasCompleteAnswers(exercises, {'exercise-1': 'a'}),
      isFalse,
    );
    expect(
      LearningRepository.hasCompleteAnswers(
        exercises,
        {'exercise-1': 'a', 'exercise-2': 'false'},
      ),
      isTrue,
    );
    expect(LearningRepository.hasCompleteAnswers([], {}), isFalse);
  });


  test('server learning streak response maps without client-side calculation', () {
    final streak = MobileLearningStreak.fromMap({
      'current_streak': 3,
      'longest_streak': 8,
      'active_today': true,
      'last_active_date': '2026-12-19',
    });

    expect(streak.currentStreak, 3);
    expect(streak.longestStreak, 8);
    expect(streak.activeToday, isTrue);
    expect(streak.lastActiveDate, DateTime(2026, 12, 19));
  });


  test('attempt request IDs are unique RFC 4122 version 4 UUIDs', () {
    final first = LearningRepository.createRequestId();
    final second = LearningRepository.createRequestId();
    final uuidPattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );

    expect(uuidPattern.hasMatch(first), isTrue);
    expect(uuidPattern.hasMatch(second), isTrue);
    expect(first, isNot(second));
  });


  test('pending submissions survive reload and can be cleared per learner', () async {
    await PendingLearningAttemptStore.save(
      userId: 'learner-1',
      lessonId: 'lesson-1',
      requestId: '00000000-0000-4000-8000-000000000001',
      answers: {'exercise-1': 'a', 'exercise-2': 'false'},
    );

    final restored = await PendingLearningAttemptStore.load(
      userId: 'learner-1',
      lessonId: 'lesson-1',
    );
    expect(restored, isNotNull);
    expect(restored!.requestId, '00000000-0000-4000-8000-000000000001');
    expect(restored.answers, {'exercise-1': 'a', 'exercise-2': 'false'});

    final otherLearner = await PendingLearningAttemptStore.load(
      userId: 'learner-2',
      lessonId: 'lesson-1',
    );
    expect(otherLearner, isNull);

    await PendingLearningAttemptStore.clear(
      userId: 'learner-1',
      lessonId: 'lesson-1',
    );
    expect(
      await PendingLearningAttemptStore.load(
        userId: 'learner-1',
        lessonId: 'lesson-1',
      ),
      isNull,
    );
  });


  MobileLearningExercise exercise({
    required String id,
    required String type,
    List<Map<String, String>> options = const [],
  }) =>
      MobileLearningExercise.fromMap({
        'id': id,
        'lesson_id': 'lesson-1',
        'exercise_order': 1,
        'exercise_type': type,
        'prompt': 'Practice question',
        'options': options,
        'explanation': '',
        'points': 1,
      });

  testWidgets('multiple-choice and true/false render selectable options',
      (WidgetTester tester) async {
    final selected = <String>[];
    final cases = [
      (
        exercise: exercise(
          id: 'mcq',
          type: 'multiple_choice',
          options: [
            {'id': 'a', 'label': 'Choice A'},
            {'id': 'b', 'label': 'Choice B'},
          ],
        ),
        expected: 'Choice B',
        answer: 'b',
      ),
      (
        exercise: exercise(
          id: 'tf',
          type: 'true_false',
          options: [
            {'id': 'true', 'label': 'True'},
            {'id': 'false', 'label': 'False'},
          ],
        ),
        expected: 'False',
        answer: 'false',
      ),
      (
        exercise: exercise(
          id: 'listening',
          type: 'listening',
          options: [
            {'id': 'word-a', 'label': 'Meaning A'},
            {'id': 'word-b', 'label': 'Meaning B'},
          ],
        ),
        expected: 'Meaning B',
        answer: 'word-b',
      ),
    ];

    for (final item in cases) {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: LearningExerciseCard(
            exercise: item.exercise,
            selectedId: null,
            enabled: true,
            onSelected: selected.add,
          ),
        ),
      ));
      expect(find.text(item.expected), findsOneWidget);
      await tester.tap(find.text(item.expected));
      await tester.pump();
      expect(selected.last, item.answer);
    }
  });

  testWidgets('fill-in-the-blank and short-answer accept typed responses',
      (WidgetTester tester) async {
    final selected = <String>[];
    for (final item in [
      (type: 'fill_blank', label: 'Your answer', answer: 'Lukenye'),
      (type: 'short_answer', label: 'Write your answer', answer: 'A full response'),
    ]) {
      final itemExercise = exercise(id: item.type, type: item.type);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: LearningExerciseCard(
            exercise: itemExercise,
            selectedId: null,
            enabled: true,
            onSelected: selected.add,
          ),
        ),
      ));
      expect(find.text(item.label), findsOneWidget);
      await tester.enterText(
        find.byKey(ValueKey('answer-${item.type}')),
        item.answer,
      );
      expect(selected.last, item.answer);
    }
  });

  testWidgets('exercise card displays server grading feedback and explanation',
      (WidgetTester tester) async {
    final itemExercise = exercise(
      id: 'feedback',
      type: 'true_false',
      options: [
        {'id': 'true', 'label': 'True'},
        {'id': 'false', 'label': 'False'},
      ],
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: LearningExerciseCard(
          exercise: itemExercise,
          selectedId: 'true',
          enabled: false,
          onSelected: (_) {},
          feedback: {
            'correct': false,
            'explanation': 'Review the lesson before trying again.',
          },
        ),
      ),
    ));

    expect(find.text('Incorrect'), findsOneWidget);
    expect(find.text('Review the lesson before trying again.'), findsOneWidget);
    final radio = tester.widget<RadioListTile<String>>(
      find.widgetWithText(RadioListTile<String>, 'True'),
    );
    expect(radio.onChanged, isNull);
  });

  testWidgets('sentence construction builds an answer from word choices',
      (WidgetTester tester) async {
    final selected = <String>[];
    final itemExercise = exercise(
      id: 'sentence',
      type: 'sentence_construction',
      options: [
        {'id': 'we', 'label': 'We'},
        {'id': 'learn', 'label': 'learn'},
        {'id': 'together', 'label': 'together'},
      ],
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: LearningExerciseCard(
          exercise: itemExercise,
          selectedId: null,
          enabled: true,
          onSelected: selected.add,
        ),
      ),
    ));

    for (final word in ['We', 'learn', 'together']) {
      await tester.tap(find.widgetWithText(ActionChip, word));
      await tester.pump();
    }
    expect(selected.last, 'We learn together');
    expect(find.text('We learn together'), findsOneWidget);
  });

  test('listening submission requires playable lesson audio', () {
    final listening = exercise(
      id: 'listening',
      type: 'listening',
      options: [
        {'id': 'hello', 'label': 'Hello'},
        {'id': 'goodbye', 'label': 'Goodbye'},
      ],
    );
    expect(
      LearningRepository.canSubmitExercises([listening], []),
      isFalse,
    );
    expect(
      LearningRepository.canSubmitExercises([listening], [
        {'type': 'audio', 'storage_path': 'approved/lesson-audio.mp3'},
      ], audioAvailable: false),
      isFalse,
    );
    expect(
      LearningRepository.canSubmitExercises([listening], [
        {'type': 'audio', 'audio_url': 'https://cdn.example.org/audio.mp3'},
      ], audioAvailable: true),
      isTrue,
    );
    expect(
      LearningRepository.canSubmitExercises([listening], [
        {'type': 'audio', 'audio_url': 'http://cdn.example.org/audio.mp3'},
      ], audioAvailable: false),
      isFalse,
    );
  });

  test('sentence construction answers normalize case and whitespace', () {
    expect(
      LearningRepository.normalizeSentenceConstructionAnswer('  We   LEARN together  '),
      'we learn together',
    );
  });

  test('sentence construction is a supported exercise format', () {
    final sentence = exercise(
      id: 'sentence',
      type: 'sentence_construction',
      options: [
        {'id': 'we', 'label': 'We'},
        {'id': 'learn', 'label': 'learn'},
      ],
    );
    expect(
      LearningRepository.canSubmitExercises([sentence], []),
      isTrue,
    );
  });

}

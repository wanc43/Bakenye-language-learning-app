import 'package:flutter/material.dart' show Icons, MaterialApp, Scrollable, ThemeMode, ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bakenye/main.dart';
import 'package:bakenye/services/learning_repository.dart';
import 'package:bakenye/services/pending_learning_attempt_store.dart';
import 'package:bakenye/services/theme_preferences.dart';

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
    expect(find.text('News'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
  });

  testWidgets('home dashboard opens the learning area', (WidgetTester tester) async {
    await tester.pumpWidget(const BakenyeApp());

    await tester.tap(find.text('Start learning'));
    await tester.pumpAndSettle();

    expect(find.text('Lukenye foundations'), findsOneWidget);
  });

  testWidgets('theme toggle switches to dark mode and persists preference',
      (WidgetTester tester) async {
    await tester.pumpWidget(const BakenyeApp());

    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.system,
    );
    await tester.tap(find.byIcon(Icons.dark_mode_rounded));
    await tester.pumpAndSettle();

    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
    expect(ThemePreferences.mode, ThemeMode.dark);
    expect(find.byIcon(Icons.light_mode_rounded), findsOneWidget);
    await ThemePreferences.setMode(ThemeMode.system);
  });

  testWidgets('Explore, Community and News open their content hubs',
      (WidgetTester tester) async {
    await tester.pumpWidget(const BakenyeApp());

    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();
    expect(find.text('Explore Bakenye heritage.'), findsOneWidget);
    final exploreScroll = find.descendant(of: find.byKey(const ValueKey('explore-scroll')), matching: find.byType(Scrollable)).first;
    for (final label in [
      'Cultural articles & stories',
      'Oral histories',
      'Clan & historical records',
      'Digital cultural archives',
    ]) {
      await tester.scrollUntilVisible(
        find.text(label),
        220,
        scrollable: exploreScroll,
      );
      expect(find.text(label), findsOneWidget);
    }

    await tester.scrollUntilVisible(
      find.text('Language & pronunciation'),
      220,
      scrollable: exploreScroll,
    );
    expect(find.text('Language & pronunciation'), findsOneWidget);
    await tester.tap(find.text('Language & pronunciation'));
    await tester.pumpAndSettle();
    expect(find.text('Vocabulary & phrases'), findsOneWidget);
    expect(find.text('Native-speaker recordings are being prepared.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Submit a story or record'),
      220,
      scrollable: find.descendant(of: find.byKey(const ValueKey('explore-scroll')), matching: find.byType(Scrollable)).first,
    );
    expect(find.text('Submit a story or record'), findsOneWidget);

    await tester.tap(find.text('Community'));
    await tester.pumpAndSettle();
    expect(find.text('Community safety'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Cultural events'),
      220,
      scrollable: find.descendant(of: find.byKey(const ValueKey('community-scroll')), matching: find.byType(Scrollable)).first,
    );
    expect(find.text('Cultural events'), findsOneWidget);

    await tester.tap(find.text('News'));
    await tester.pumpAndSettle();
    expect(find.text('Bakenye News'), findsOneWidget);
    expect(find.textContaining('No news has been published yet'), findsOneWidget);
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
      scrollable: find.byType(Scrollable).first,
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

    expect(find.textContaining('Guest browsing is available'), findsOneWidget);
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

}

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/learning_repository.dart';

class LearningDashboardPage extends StatefulWidget {
  const LearningDashboardPage({super.key, required this.repository});

  final LearningRepository repository;

  @override
  State<LearningDashboardPage> createState() => _LearningDashboardPageState();
}

class _LearningDashboardPageState extends State<LearningDashboardPage> {
  late Future<_DashboardData> _data;

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  Future<_DashboardData> _load() async {
    // Independent requests run concurrently instead of serially.
    final initial = await Future.wait([
      widget.repository.getPublishedCourses(),
      widget.repository.getMyProgress(),
      widget.repository.getMyStreak(),
    ]);
    final courses = initial[0] as List<MobileLearningCourse>;
    final progress = initial[1] as List<MobileLearningProgress>;
    final streak = initial[2] as MobileLearningStreak;

    final lessonLists = await Future.wait(
      courses.map((course) =>
          widget.repository.getPublishedLessons(course.id)),
    );
    final lessonsByCourse = <String, List<MobileLearningLesson>>{
      for (var index = 0; index < courses.length; index++)
        courses[index].id: lessonLists[index],
    };

    return _DashboardData(
      courses: courses,
      lessonsByCourse: lessonsByCourse,
      progressByLesson: {for (final item in progress) item.lessonId: item},
      streak: streak,
    );
  }

  void _retry() => setState(() => _data = _load());

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    return Scaffold(
      appBar: AppBar(title: const Text('Your learning progress')),
      body: user == null
          ? const _GuestProgress()
          : FutureBuilder<_DashboardData>(
              future: _data,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return _DashboardError(onRetry: _retry);
                }
                final data = snapshot.data!;
                final publishedLessonIds = data.lessonsByCourse.values
                    .expand((lessons) => lessons)
                    .map((lesson) => lesson.id)
                    .toSet();
                // Exclude archived/unpublished lesson records from learner totals.
                final publishedProgress = data.progressByLesson.values
                    .where((item) => publishedLessonIds.contains(item.lessonId))
                    .toList(growable: false);
                final totalLessons = publishedLessonIds.length;
                final completed = publishedProgress
                    .where((item) => item.completedAt != null)
                    .length;
                final xp = publishedProgress.fold<int>(
                    0, (total, item) => total + item.xpEarned);
                final attempts = publishedProgress.fold<int>(
                    0, (total, item) => total + item.attemptsCount);
                final percent = totalLessons == 0
                    ? 0
                    : ((completed / totalLessons) * 100).round();

                return ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: const Color(0xFF142B45),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('YOUR OVERALL PROGRESS',
                              style: TextStyle(
                                  color: Color(0xFFD6A84F),
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1)),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              _Metric(value: '$completed', label: 'Completed'),
                              _Metric(value: '$xp', label: 'XP earned'),
                              _Metric(value: '$attempts', label: 'Attempts'),
                            ],
                          ),
                          const SizedBox(height: 18),
                          TweenAnimationBuilder<double>(
                            tween: Tween(
                              begin: 0,
                              end: totalLessons == 0 ? 0 : completed / totalLessons,
                            ),
                            duration: const Duration(milliseconds: 900),
                            curve: Curves.easeOutCubic,
                            builder: (context, value, child) => ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: LinearProgressIndicator(
                                value: value,
                                minHeight: 10,
                                backgroundColor: Colors.white24,
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                    Color(0xFFD6A84F)),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            totalLessons == 0
                                ? 'No published lessons yet'
                                : '$percent% of published lessons completed',
                            style: const TextStyle(color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    _StreakCard(streak: data.streak),
                    const SizedBox(height: 14),
                    _AchievementPanel(xp: xp, completedLessons: completed, streak: data.streak.currentStreak),
                    const SizedBox(height: 24),
                    Text('Course progress',
                        style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.onSurface)),
                    const SizedBox(height: 10),
                    if (data.courses.isEmpty)
                      const Text('Published courses will appear here.')
                    else
                      for (final course in data.courses)
                        _CourseProgress(
                          course: course,
                          lessons: data.lessonsByCourse[course.id] ?? const [],
                          progressByLesson: data.progressByLesson,
                        ),
                    const SizedBox(height: 12),
                    Text(
                      'Progress is calculated from server-saved lesson records. XP and completion are not calculated or awarded by this device.',
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.45, fontSize: 12),
                    ),
                  ],
                );
              },
            ),
    );
  }
}

class _DashboardData {
  const _DashboardData({
    required this.courses,
    required this.lessonsByCourse,
    required this.progressByLesson,
    required this.streak,
  });

  final List<MobileLearningCourse> courses;
  final Map<String, List<MobileLearningLesson>> lessonsByCourse;
  final Map<String, MobileLearningProgress> progressByLesson;
  final MobileLearningStreak streak;
}

class _StreakCard extends StatelessWidget {
  const _StreakCard({required this.streak});

  final MobileLearningStreak streak;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.85, end: 1.0),
                duration: const Duration(milliseconds: 650),
                curve: Curves.elasticOut,
                builder: (context, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                child: const Icon(Icons.local_fire_department_rounded,
                    size: 38, color: Color(0xFFD6A84F)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${streak.currentStreak} day learning streak',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      streak.currentStreak == 0
                          ? 'Submit a lesson exercise today to start a streak.'
                          : 'Longest streak: ${streak.longestStreak} days',
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'A learning day is counted when you submit an exercise. Days follow Uganda time.',
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 11, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}


class _AchievementPanel extends StatelessWidget {
  const _AchievementPanel({
    required this.xp,
    required this.completedLessons,
    required this.streak,
  });

  final int xp;
  final int completedLessons;
  final int streak;

  @override
  Widget build(BuildContext context) {
    final level = (xp ~/ 100) + 1;
    final progress = (xp % 100) / 100;
    final badges = <(String, IconData, bool)>[
      ('First lesson', Icons.school_rounded, completedLessons >= 1),
      ('3-day streak', Icons.local_fire_department_rounded, streak >= 3),
      ('100 XP', Icons.stars_rounded, xp >= 100),
      ('5 lessons', Icons.workspace_premium_rounded, completedLessons >= 5),
    ];
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.emoji_events_rounded, color: Color(0xFFD6A84F)),
              const SizedBox(width: 9),
              Expanded(child: Text('Level ' + level.toString() + ' · Language learner',
                  style: const TextStyle(fontWeight: FontWeight.bold))),
              Text(xp.toString() + ' XP',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ]),
            const SizedBox(height: 12),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: progress),
              duration: const Duration(milliseconds: 800),
              builder: (context, value, child) => ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: LinearProgressIndicator(
                  value: value,
                  minHeight: 8,
                  backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                  valueColor: const AlwaysStoppedAnimation(Color(0xFFD6A84F)),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text((100 - (xp % 100)).toString() + ' XP to the next level',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 11)),
            const SizedBox(height: 14),
            const Text('Achievements', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 9),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final badge in badges)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: badge.$3 ? Theme.of(context).colorScheme.secondaryContainer : Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(badge.$2, size: 15,
                          color: badge.$3 ? Theme.of(context).colorScheme.onSecondaryContainer : Theme.of(context).colorScheme.onSurfaceVariant),
                      const SizedBox(width: 5),
                      Text(badge.$1, style: const TextStyle(fontSize: 11)),
                    ]),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 25,
                    fontWeight: FontWeight.bold)),
            Text(label,
                style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ],
        ),
      );
}

class _CourseProgress extends StatelessWidget {
  const _CourseProgress({
    required this.course,
    required this.lessons,
    required this.progressByLesson,
  });

  final MobileLearningCourse course;
  final List<MobileLearningLesson> lessons;
  final Map<String, MobileLearningProgress> progressByLesson;

  @override
  Widget build(BuildContext context) {
    final completed = lessons.where((lesson) {
      return progressByLesson[lesson.id]?.completedAt != null;
    }).length;
    final percent =
        lessons.isEmpty ? 0.0 : completed / lessons.length.toDouble();

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(course.title,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: LinearProgressIndicator(
                value: percent,
                minHeight: 7,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              lessons.isEmpty
                  ? 'No published lessons'
                  : '$completed of ${lessons.length} lessons completed',
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuestProgress extends StatelessWidget {
  const _GuestProgress();

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.insights_rounded,
                  size: 52, color: Theme.of(context).colorScheme.onSurface),
              const SizedBox(height: 16),
              const Text('Save your learning progress',
                  style: TextStyle(
                      fontSize: 21, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(
                'You can browse courses as a guest. Sign in from Profile to submit exercises and view progress synced to your account.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.5),
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Back to courses'),
              ),
            ],
          ),
        ),
      );
}

class _DashboardError extends StatelessWidget {
  const _DashboardError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Your synced progress could not be loaded. Check your connection and try again.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
            ],
          ),
        ),
      );
}

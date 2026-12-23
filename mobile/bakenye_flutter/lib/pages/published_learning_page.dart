import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/learning_repository.dart';
import '../services/pending_learning_attempt_store.dart';
import '../services/sound_preferences.dart';
import 'learning_dashboard_page.dart';
import 'vocabulary_page.dart';

class PublishedLearningPage extends StatefulWidget {
  const PublishedLearningPage({super.key});

  @override
  State<PublishedLearningPage> createState() => _PublishedLearningPageState();
}

class _PublishedLearningPageState extends State<PublishedLearningPage> {
  late final LearningRepository _repository;
  late Future<List<MobileLearningCourse>> _courses;
  late Future<MobileLearningLesson?> _continueLesson;

  Future<MobileLearningLesson?> _loadContinueLesson() async {
    if (Supabase.instance.client.auth.currentUser == null) return null;
    final courses = await _repository.getPublishedCourses();
    final progress = await _repository.getMyProgress();
    final completedIds = progress
        .where((item) => item.completedAt != null)
        .map((item) => item.lessonId)
        .toSet();
    for (final course in courses) {
      final lessons = await _repository.getPublishedLessons(course.id);
      for (final lesson in lessons) {
        if (!completedIds.contains(lesson.id)) return lesson;
      }
    }
    return null;
  }

  void _openLesson(MobileLearningLesson lesson) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PublishedLessonPage(
        lesson: lesson,
        repository: _repository,
      ),
    ));
  }

  @override
  void initState() {
    super.initState();
    _repository = LearningRepository(Supabase.instance.client);
    _courses = _repository.getPublishedCourses();
    _continueLesson = _loadContinueLesson();
  }

  void _reload() => setState(() {
        _courses = _repository.getPublishedCourses();
        _continueLesson = _loadContinueLesson();
      });

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: const Color(0xFF142B45),
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.translate_rounded, color: Color(0xFFD6A84F)),
                  SizedBox(width: 9),
                  Text('LUKENYE LEARNING PATH',
                    style: TextStyle(
                      color: Color(0xFFD6A84F),
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                    )),
                ]),
                SizedBox(height: 14),
                Text('Learn Lukenye',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 27,
                    fontWeight: FontWeight.w900,
                  )),
                SizedBox(height: 7),
                Text(
                  'Build your language skills one short lesson at a time. Start with a course, practise, and track your progress.',
                  style: TextStyle(color: Colors.white70, height: 1.45),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const VocabularyPage(supabaseConfigured: true),
            )),
            icon: const Icon(Icons.record_voice_over_rounded),
            label: const Text('Vocabulary & phrases'),
          )),
          const SizedBox(height: 12),
          StreamBuilder<AuthState>(
            stream: Supabase.instance.client.auth.onAuthStateChange,
            builder: (context, snapshot) {
              if (Supabase.instance.client.auth.currentUser == null) {
                return const SizedBox.shrink();
              }
              return Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => LearningDashboardPage(
                        repository: _repository,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.insights_rounded),
                  label: const Text('Your progress'),
                ),
              );
            },
          ),
          FutureBuilder<MobileLearningLesson?>(
            future: _continueLesson,
            builder: (context, snapshot) {
              if (Supabase.instance.client.auth.currentUser == null ||
                  snapshot.connectionState == ConnectionState.waiting ||
                  (!snapshot.hasData && !snapshot.hasError)) {
                return const SizedBox.shrink();
              }
              if (snapshot.hasError) {
                return Card(
                  elevation: 0,
                  child: ListTile(
                    leading: const Icon(Icons.sync_problem_rounded),
                    title: const Text('Learning progress unavailable'),
                    subtitle: const Text('Open a course to continue, or retry.'),
                    trailing: IconButton(
                      tooltip: 'Retry',
                      onPressed: () => setState(() => _continueLesson = _loadContinueLesson()),
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ),
                );
              }
              final lesson = snapshot.data;
              if (lesson == null) {
                return const Card(
                  elevation: 0,
                  child: ListTile(
                    leading: Icon(Icons.emoji_events_rounded),
                    title: Text('All published lessons completed'),
                    subtitle: Text('Check back when new lessons are published.'),
                  ),
                );
              }
              return Card(
                elevation: 0,
                child: ListTile(
                  leading: const Icon(Icons.play_circle_fill_rounded, color: Color(0xFFD6A84F), size: 34),
                  title: const Text('Continue learning', style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(lesson.title),
                  trailing: const Icon(Icons.arrow_forward_rounded),
                  onTap: () => _openLesson(lesson),
                ),
              );
            },
          ),
          const SizedBox(height: 18),
          const Text('Your learning paths',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF142B45))),
          const SizedBox(height: 10),
          FutureBuilder<List<MobileLearningCourse>>(
            future: _courses,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: Padding(
                  padding: EdgeInsets.all(28),
                  child: CircularProgressIndicator(),
                ));
              }
              if (snapshot.hasError) {
                return _LoadMessage(
                  message: "Bakenye's published course catalogue is unavailable. The learning database migration may still be pending; check your connection and retry.",
                  onRetry: _reload,
                );
              }
              final courses = snapshot.data ?? const <MobileLearningCourse>[];
              if (courses.isEmpty) {
                return const _EmptyMessage(
                  message: 'No courses have been published yet. Verified lessons will appear here when administrators publish them.',
                );
              }
              return Column(
                children: [
                  for (final course in courses)
                    _CourseCard(
                      course: course,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => PublishedCoursePage(
                            course: course,
                            repository: _repository,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          const _InfoMessage(
            text: 'Browse published lessons without an account. Sign in is required only to submit exercises and save synced progress.',
          ),
        ],
      );
}

class PublishedCoursePage extends StatefulWidget {
  const PublishedCoursePage({
    super.key,
    required this.course,
    required this.repository,
  });

  final MobileLearningCourse course;
  final LearningRepository repository;

  @override
  State<PublishedCoursePage> createState() => _PublishedCoursePageState();
}

class _PublishedCoursePageState extends State<PublishedCoursePage> {
  late Future<List<MobileLearningLesson>> _lessons;
  late Future<List<Map<String, dynamic>>> _roadmap;
  Future<List<MobileLearningProgress>>? _progress;

  void _refreshProgress() {
    if (mounted && Supabase.instance.client.auth.currentUser != null) {
      setState(() => _progress = widget.repository.getMyProgress());
    }
  }

  Future<List<Map<String, dynamic>>> _loadRoadmap() async {
    final rows = await Supabase.instance.client
        .from('learning_course_roadmap_steps')
        .select('id, step_order, title, description, target_minutes')
        .eq('course_id', widget.course.id)
        .order('step_order');
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  @override
  void initState() {
    super.initState();
    _lessons = widget.repository.getPublishedLessons(widget.course.id);
    _roadmap = _loadRoadmap();
    if (Supabase.instance.client.auth.currentUser != null) {
      _progress = widget.repository.getMyProgress();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.course.title)),
        body: FutureBuilder<List<MobileLearningLesson>>(
          future: _lessons,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return _LoadMessage(
                message: 'Lessons are unavailable. The learning database migration may still be pending; check your connection and retry.',
                onRetry: () => setState(() {
                  _lessons = widget.repository.getPublishedLessons(widget.course.id);
                }),
              );
            }
            final lessons = snapshot.data ?? const <MobileLearningLesson>[];
            if (lessons.isEmpty) {
              return const _EmptyMessage(
                message: 'This course has no published lessons yet.',
              );
            }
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
                      Text(widget.course.level.toUpperCase(),
                          style: const TextStyle(color: Color(0xFFD6A84F),
                              fontWeight: FontWeight.bold)),
                      const SizedBox(height: 10),
                      Text(widget.course.title,
                          style: const TextStyle(color: Colors.white,
                              fontSize: 23, fontWeight: FontWeight.bold)),
                      if (widget.course.description.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(widget.course.description,
                            style: const TextStyle(color: Colors.white70)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _roadmap,
                  builder: (context, roadmapSnapshot) {
                    final steps = roadmapSnapshot.data ?? const <Map<String, dynamic>>[];
                    if (steps.isEmpty) return const SizedBox.shrink();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Course roadmap', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF142B45))),
                        const SizedBox(height: 10),
                        for (final step in steps)
                          Card(
                            elevation: 0,
                            child: ListTile(
                              leading: CircleAvatar(child: Text(step['step_order'].toString())),
                              title: Text(step['title']?.toString() ?? ''),
                              subtitle: Text((step['description'] ?? '').toString() + '\n' + (step['target_minutes'] ?? 0).toString() + ' min target'),
                            ),
                          ),
                        const SizedBox(height: 16),
                      ],
                    );
                  },
                ),
                FutureBuilder<List<MobileLearningProgress>>(
                  future: _progress,
                  builder: (context, progressSnapshot) {
                    final signedIn = Supabase.instance.client.auth.currentUser != null;
                    final progress = {
                      for (final item in progressSnapshot.data ?? const <MobileLearningProgress>[])
                        item.lessonId: item,
                    };
                    final progressReady = !signedIn ||
                        (progressSnapshot.connectionState == ConnectionState.done &&
                            !progressSnapshot.hasError);
                    var previousLessonCompleted = true;
                    final lessonTiles = <Widget>[];
                    for (final lesson in lessons) {
                      final item = progress[lesson.id];
                      final completed = item?.completedAt != null;
                      final locked = signedIn && progressReady &&
                          !previousLessonCompleted && !completed;
                      final canOpen = progressReady && !locked;
                      lessonTiles.add(Card(
                        elevation: 0,
                        child: ListTile(
                          leading: Icon(
                            completed
                                ? Icons.check_circle_rounded
                                : locked
                                    ? Icons.lock_outline_rounded
                                    : Icons.play_circle_outline_rounded,
                            color: locked ? const Color(0xFF98A2B3) : const Color(0xFF142B45),
                          ),
                          title: Text(lesson.title),
                          subtitle: Text([
                            if (lesson.summary.isNotEmpty) lesson.summary,
                            '${lesson.estimatedMinutes} min · ${lesson.xpReward} XP',
                            if (item != null)
                              '${completed ? 'Completed' : 'Practised'} · Best: ${item.bestScore}%',
                            if (locked) 'Complete the previous lesson to unlock this one.',
                            if (signedIn && !progressReady && !progressSnapshot.hasError)
                              'Checking your learning progress…',
                          ].join('\\n')),
                          isThreeLine: true,
                          trailing: Icon(
                            locked ? Icons.lock_rounded : Icons.chevron_right_rounded,
                            color: locked ? const Color(0xFF98A2B3) : null,
                          ),
                          onTap: canOpen
                              ? () async {
                                  await Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => PublishedLessonPage(
                                        lesson: lesson,
                                        repository: widget.repository,
                                      ),
                                    ),
                                  );
                                  _refreshProgress();
                                }
                              : null,
                        ),
                      ));
                      if (!completed) previousLessonCompleted = false;
                    }
                    return Column(
                      children: [
                        if (signedIn && progressSnapshot.connectionState == ConnectionState.waiting)
                          const Padding(
                            padding: EdgeInsets.all(12),
                            child: LinearProgressIndicator(),
                          ),
                        if (progressSnapshot.hasError)
                          TextButton.icon(
                            onPressed: _refreshProgress,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Could not load progress. Retry'),
                          ),
                        ...lessonTiles,
                      ],
                    );
                  },
                ),
              ],
            );
          },
        ),
      );
}

class PublishedLessonPage extends StatefulWidget {
  const PublishedLessonPage({
    super.key,
    required this.lesson,
    required this.repository,
  });

  final MobileLearningLesson lesson;
  final LearningRepository repository;

  @override
  State<PublishedLessonPage> createState() => _PublishedLessonPageState();
}

class _PublishedLessonPageState extends State<PublishedLessonPage> {
  late Future<List<MobileLearningExercise>> _exercises;
  late Future<List<Map<String, dynamic>>> _games;
  final Map<String, String> _answers = {};
  bool _submitting = false;
  String? _pendingRequestId;
  bool _restoringPendingAttempt = true;
  MobileLearningAttemptResult? _result;
  String? _message;

  @override
  void initState() {
    super.initState();
    _exercises = widget.repository.getPublishedExercises(widget.lesson.id);
    _games = _loadGames();
    _restorePendingAttempt();
  }

  Future<List<Map<String, dynamic>>> _loadGames() async {
    final rows = await Supabase.instance.client
        .from('learning_game_challenges')
        .select('id, title, game_type, instructions')
        .eq('lesson_id', widget.lesson.id)
        .eq('is_published', true)
        .order('sort_order');
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }
  Future<void> _restorePendingAttempt() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) {
      if (mounted) setState(() => _restoringPendingAttempt = false);
      return;
    }
    try {
      final pending = await PendingLearningAttemptStore.load(
        userId: userId,
        lessonId: widget.lesson.id,
      );
      if (!mounted) return;
      setState(() {
        if (pending != null) {
          _pendingRequestId = pending.requestId;
          _answers.addAll(pending.answers);
          _message =
              'An earlier submission was not confirmed. Retry safely using the saved answers.';
        }
        _restoringPendingAttempt = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _message = 'A saved submission could not be restored from this device.';
          _restoringPendingAttempt = false;
        });
      }
    }
  }

  Future<void> _submit(List<MobileLearningExercise> exercises) async {
    if (!LearningRepository.hasCompleteAnswers(exercises, _answers)) {
      setState(() => _message = 'Answer every question before submitting.');
      return;
    }
    if (Supabase.instance.client.auth.currentUser == null) {
      setState(() => _message =
          'Sign in from the Profile tab before submitting an exercise. Your lesson remains available to browse.');
      return;
    }
    setState(() {
      _submitting = true;
      _message = null;
    });
    try {
      final userId = Supabase.instance.client.auth.currentUser!.id;
      _pendingRequestId ??= LearningRepository.createRequestId();
      await PendingLearningAttemptStore.save(
        userId: userId,
        lessonId: widget.lesson.id,
        requestId: _pendingRequestId!,
        answers: Map<String, String>.from(_answers),
      );
      final result = await widget.repository.submitAttempt(
        lessonId: widget.lesson.id,
        answersByExerciseId: Map<String, dynamic>.from(_answers),
        requestId: _pendingRequestId!,
      );
      if (mounted) {
        setState(() => _result = result);
        if (result.passed) {
          await SoundPreferences.correctAnswer();
        } else {
          await SoundPreferences.incorrectAnswer();
        }
      }
      // If local cleanup fails, a later retry safely receives the cached
      // server result because the request ID and payload remain unchanged.
      try {
        await PendingLearningAttemptStore.clear(
          userId: userId,
          lessonId: widget.lesson.id,
        );
        if (mounted) setState(() => _pendingRequestId = null);
      } catch (_) {
        // Keep the saved idempotency key; replaying it cannot double-count.
      }
    } catch (_) {
      if (mounted) {
        setState(() => _message =
            'Your attempt could not be submitted. Check your connection and try again.');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _discardPendingAttempt() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard saved attempt?'),
        content: const Text(
          'If the server already received it, starting again may create another attempt. The server still awards lesson XP only once.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard != true) return;
    await PendingLearningAttemptStore.clear(
      userId: userId,
      lessonId: widget.lesson.id,
    );
    if (!mounted) return;
    setState(() {
      _pendingRequestId = null;
      _answers.clear();
      _message = null;
    });
  }

  Widget _contentBlock(Map<String, dynamic> block) {
    final type = block['type'];
    final text = block['text']?.toString() ?? '';
    switch (type) {
      case 'heading':
        return Padding(padding: const EdgeInsets.only(top: 18, bottom: 8), child: Text(text, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF142B45))));
      case 'paragraph':
        return Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(text, style: const TextStyle(fontSize: 16, height: 1.6)));
      case 'example':
        return Card(elevation: 0, color: const Color(0xFFF1F3F7), child: ListTile(title: Text(block['label']?.toString() ?? 'Example'), subtitle: Text(text)));
      case 'vocabulary':
        return _PronunciationCard(term: block['term']?.toString() ?? '[Vocabulary placeholder]', meaning: block['translation']?.toString() ?? '', pronunciation: block['pronunciation_hint']?.toString(), audioUrl: block['audio_url']?.toString(), reviewStatus: block['review_status']?.toString() ?? 'pending');
      case 'audio':
        return _AudioContentCard(title: block['title']?.toString() ?? 'Audio practice', description: block['description']?.toString() ?? '', audioUrl: block['audio_url']?.toString(), placeholderLabel: block['placeholder_label']?.toString() ?? 'Recording pending');
      case 'video':
        return _VideoPlaceholderCard(title: block['title']?.toString() ?? 'Lesson video', description: block['description']?.toString() ?? '', videoUrl: block['video_url']?.toString(), placeholderLabel: block['placeholder_label']?.toString() ?? 'Video upload pending');
      case 'game':
        return const SizedBox.shrink();
      case 'image':
        return Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(block['alt']?.toString() ?? 'Image', style: const TextStyle(color: Color(0xFF667085))));
      default:
        return const SizedBox.shrink();
    }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.lesson.title)),
        body: FutureBuilder<List<MobileLearningExercise>>(
          future: _exercises,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return _LoadMessage(
                message: 'Exercises are unavailable. The learning database migration may still be pending; check your connection and retry.',
                onRetry: () => setState(() {
                  _exercises = widget.repository.getPublishedExercises(widget.lesson.id);
                }),
              );
            }
            final exercises = snapshot.data ?? const <MobileLearningExercise>[];
            final hasUnsupported = exercises.any((exercise) =>
                exercise.type != 'multiple_choice' && exercise.type != 'true_false');
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (widget.lesson.content.isEmpty)
                  const _InfoMessage(text: 'This lesson has no published reading material.')
                else
                  for (final block in widget.lesson.content) _contentBlock(block),
                if (exercises.isNotEmpty) ...[
                  FutureBuilder<List<Map<String, dynamic>>>(
                    future: _games,
                    builder: (context, gameSnapshot) {
                      final games = gameSnapshot.data ?? const <Map<String, dynamic>>[];
                      if (games.isEmpty) return const SizedBox.shrink();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Game challenges', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold, color: Color(0xFF142B45))),
                          const SizedBox(height: 10),
                          for (final game in games)
                            Card(elevation: 0, color: const Color(0xFFFFF7E8), child: ListTile(
                              leading: const Icon(Icons.sports_esports_rounded, color: Color(0xFF8A6A2E)),
                              title: Text(game['title']?.toString() ?? 'Challenge'),
                              subtitle: Text((game['instructions'] ?? '').toString()),
                              trailing: const Icon(Icons.stars_rounded, color: Color(0xFF8A6A2E)),
                            )),
                          const SizedBox(height: 12),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 20),
                  if (_restoringPendingAttempt)
                    const LinearProgressIndicator(),
                  if (_pendingRequestId != null && _result == null)
                    const _InfoMessage(
                      text: 'An unconfirmed attempt is saved on this device. Retrying uses the same request ID, so a completed server submission will not be counted twice.',
                    ),
                  const Text('Practice',
                      style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold,
                          color: Color(0xFF142B45))),
                  const SizedBox(height: 10),
                  for (final exercise in exercises)
                    _ExerciseCard(
                      exercise: exercise,
                      selectedId: _answers[exercise.id],
                      enabled: _result == null,
                      onSelected: (value) => setState(() {
                        _answers[exercise.id] = value;
                      }),
                    ),
                  if (hasUnsupported)
                    const _InfoMessage(
                      text: 'This lesson contains an exercise format not yet supported on Android. Submission is disabled to avoid recording an incomplete attempt.',
                    ),
                  if (_message != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text(_message!, style: const TextStyle(height: 1.4)),
                    ),
                  if (_result != null)
                    Card(
                      elevation: 0,
                      child: ListTile(
                        title: Text(_result!.passed ? 'Lesson passed' : 'Keep practising'),
                        subtitle: Text(
                          '${_result!.score}% · ${_result!.correctCount}/${_result!.questionCount} correct · +${_result!.xpAwarded} XP',
                        ),
                      ),
                    ),
                  FilledButton(
                    onPressed: _submitting ||
                            _restoringPendingAttempt ||
                            _result != null ||
                            hasUnsupported
                        ? null
                        : () => _submit(exercises),
                    child: Text(_submitting ? 'Submitting…' : 'Submit answers'),
                  ),
                  if (_pendingRequestId != null && _result == null)
                    TextButton(
                      onPressed: _submitting ? null : _discardPendingAttempt,
                      child: const Text('Discard saved attempt'),
                    ),
                ] else
                  const _InfoMessage(
                    text: 'No exercises have been published for this lesson yet.',
                  ),
              ],
            );
          },
        ),
      );
}

class _PronunciationCard extends StatelessWidget {
  const _PronunciationCard({required this.term, required this.meaning, required this.pronunciation, required this.audioUrl, required this.reviewStatus});
  final String term; final String meaning; final String? pronunciation; final String? audioUrl; final String reviewStatus;
  @override Widget build(BuildContext context) => Card(elevation: 0, child: ListTile(
    leading: const Icon(Icons.record_voice_over_rounded, color: Color(0xFF142B45)),
    title: Text(term, style: const TextStyle(fontWeight: FontWeight.bold)),
    subtitle: Text(meaning + '\n' + (pronunciation ?? 'Speaker pronunciation pending') + '\nStatus: ' + reviewStatus),
    isThreeLine: true,
    trailing: audioUrl != null && audioUrl!.startsWith('https://') ? _InlineAudioButton(url: audioUrl!) : const Tooltip(message: 'Speaker recording has not been uploaded', child: Icon(Icons.mic_off_outlined)),
  ));
}

class _AudioContentCard extends StatelessWidget {
  const _AudioContentCard({required this.title, required this.description, required this.audioUrl, required this.placeholderLabel});
  final String title; final String description; final String? audioUrl; final String placeholderLabel;
  @override Widget build(BuildContext context) => Card(elevation: 0, child: ListTile(
    leading: const Icon(Icons.headphones_rounded, color: Color(0xFF142B45)),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
    subtitle: Text(description + '\n' + (audioUrl == null || audioUrl!.isEmpty ? placeholderLabel : 'Recording ready')),
    isThreeLine: true,
    trailing: audioUrl != null && audioUrl!.startsWith('https://') ? _InlineAudioButton(url: audioUrl!) : const Icon(Icons.audio_file_outlined, color: Color(0xFF98A2B3)),
  ));
}

class _InlineAudioButton extends StatefulWidget {
  const _InlineAudioButton({required this.url}); final String url;
  @override State<_InlineAudioButton> createState() => _InlineAudioButtonState();
}
class _InlineAudioButtonState extends State<_InlineAudioButton> {
  final AudioPlayer _player = AudioPlayer(); bool _playing = false;
  @override void initState() { super.initState(); _player.onPlayerStateChanged.listen((state) { if (mounted) setState(() => _playing = state == PlayerState.playing); }); }
  Future<void> _toggle() async { if (_playing) { await _player.pause(); } else { await _player.play(UrlSource(widget.url)); } }
  @override void dispose() { _player.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) => IconButton(tooltip: _playing ? 'Pause audio' : 'Play audio', onPressed: _toggle, icon: Icon(_playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded));
}

class _VideoPlaceholderCard extends StatelessWidget {
  const _VideoPlaceholderCard({required this.title, required this.description, required this.videoUrl, required this.placeholderLabel});
  final String title; final String description; final String? videoUrl; final String placeholderLabel;
  @override Widget build(BuildContext context) => Card(elevation: 0, clipBehavior: Clip.antiAlias, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Container(height: 132, width: double.infinity, color: const Color(0xFF142B45), child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.play_circle_outline_rounded, size: 46, color: Colors.white), SizedBox(height: 6), Text('VIDEO LESSON', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, letterSpacing: 1.1))])),
    ListTile(title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)), subtitle: Text(description + '\n' + (videoUrl == null || videoUrl!.isEmpty ? placeholderLabel : 'Video URL saved; playback integration pending'))),
  ]));
}
class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard({
    required this.exercise,
    required this.selectedId,
    required this.enabled,
    required this.onSelected,
  });

  final MobileLearningExercise exercise;
  final String? selectedId;
  final bool enabled;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(exercise.prompt,
                  style: const TextStyle(fontWeight: FontWeight.w600,
                      fontSize: 16)),
              const SizedBox(height: 8),
              for (final option in exercise.options)
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  value: option.id,
                  groupValue: selectedId,
                  onChanged: enabled && selectedId == null
                      ? (value) {
                          if (value != null) onSelected(value);
                        }
                      : null,
                  title: Text(option.label),
                ),
            ],
          ),
        ),
      );
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({required this.course, required this.onTap});

  final MobileLearningCourse course;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 58,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF0F7),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: const Icon(Icons.menu_book_rounded,
                    color: Color(0xFF142B45), size: 27),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF4DE),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(course.level.toUpperCase(),
                          style: const TextStyle(
                            color: Color(0xFF8A6A2E),
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: .6,
                          )),
                      ),
                      const SizedBox(height: 7),
                      Text(course.title,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      if (course.description.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(course.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            height: 1.35,
                            fontSize: 12,
                          )),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.arrow_forward_rounded, color: Color(0xFF142B45)),
              ],
            ),
          ),
        ),
      );
}

class _LoadMessage extends StatelessWidget {
  const _LoadMessage({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Text(message, style: const TextStyle(height: 1.5)),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      );
}

class _EmptyMessage extends StatelessWidget {
  const _EmptyMessage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Text(message, textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF667085), height: 1.5)),
      );
}

class _InfoMessage extends StatelessWidget {
  const _InfoMessage({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF7E8),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFF1E2C4)),
        ),
        child: Text(text,
            style: const TextStyle(color: Color(0xFF604B2B), height: 1.45)),
      );
}

import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/learning_repository.dart';
import '../services/pending_learning_attempt_store.dart';
import 'learning_dashboard_page.dart';
import 'demo_learning_page.dart';
import 'vocabulary_page.dart';
import 'listening_practice_page.dart';

class PublishedLearningPage extends StatefulWidget {
  const PublishedLearningPage({super.key});

  @override
  State<PublishedLearningPage> createState() => _PublishedLearningPageState();
}

class _PublishedLearningPageState extends State<PublishedLearningPage> {
  late final LearningRepository _repository;
  late Future<List<MobileLearningCourse>> _courses;

  @override
  void initState() {
    super.initState();
    _repository = LearningRepository(Supabase.instance.client);
    _courses = _repository.getPublishedCourses();
  }

  void _reload() => setState(() => _courses = _repository.getPublishedCourses());

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          const Text('Learn Lukenye',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold,
                  color: Color(0xFF142B45))),
          const SizedBox(height: 6),
          const Text('Courses published by the Bakenye learning team.',
              style: TextStyle(color: Color(0xFF667085))),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const VocabularyPage(supabaseConfigured: true),
                ),
              ),
              icon: const Icon(Icons.record_voice_over_rounded),
              label: const Text('Vocabulary & pronunciation'),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ListeningPracticePage()),
              ),
              icon: const Icon(Icons.headphones),
              label: const Text('Listening practice'),
            ),
          ),
          const SizedBox(height: 16),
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
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const DemoLearningPage(),
              ),
            ),
            icon: const Icon(Icons.science_outlined),
            label: const Text('Explore demo courses'),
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
  late Future<_CoursePathData> _path;

  @override
  void initState() {
    super.initState();
    _path = _loadPath();
  }

  Future<_CoursePathData> _loadPath() async {
    final lessons = await widget.repository.getPublishedLessons(widget.course.id);
    final signedIn = Supabase.instance.client.auth.currentUser != null;
    final progress = signedIn
        ? await widget.repository.getMyProgress()
        : const <MobileLearningProgress>[];
    return _CoursePathData(
      lessons: lessons,
      signedIn: signedIn,
      completed: {
        for (final item in progress)
          if (item.completedAt != null) item.lessonId,
      },
    );
  }

  void _reload() => setState(() => _path = _loadPath());

  Future<void> _openLesson(MobileLearningLesson lesson) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PublishedLessonPage(
          lesson: lesson,
          repository: widget.repository,
        ),
      ),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.course.title)),
        body: FutureBuilder<_CoursePathData>(
          future: _path,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return _LoadMessage(
                message: 'The learning path could not be loaded. Check your connection and retry.',
                onRetry: _reload,
              );
            }
            final data = snapshot.data!;
            final lessons = data.lessons;
            if (lessons.isEmpty) {
              return const _EmptyMessage(
                message: 'This course has no published lessons yet.',
              );
            }
            final completed = lessons.where((l) => data.completed.contains(l.id)).length;
            final next = lessons.indexWhere((l) => !data.completed.contains(l.id));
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
                      const SizedBox(height: 16),
                      LinearProgressIndicator(
                        value: completed / lessons.length,
                        backgroundColor: Colors.white24,
                        valueColor: const AlwaysStoppedAnimation(Color(0xFFD6A84F)),
                      ),
                      const SizedBox(height: 8),
                      Text('$completed of ${lessons.length} lessons completed',
                          style: const TextStyle(color: Colors.white70)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (!data.signedIn)
                  const _InfoMessage(text: 'Guest preview: all lessons are browsable. Sign in to save progress and follow the learning path.')
                else if (next >= 0)
                  FilledButton.icon(
                    onPressed: () => _openLesson(lessons[next]),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Continue learning'),
                  )
                else
                  const _InfoMessage(text: 'Course completed. You can review any lesson below.'),
                const SizedBox(height: 16),
                Text('Learning path', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                for (int i = 0; i < lessons.length; i++)
                  _PathLessonTile(
                    lesson: lessons[i],
                    number: i + 1,
                    completed: data.completed.contains(lessons[i].id),
                    locked: data.signedIn && next >= 0 && i > next &&
                        !data.completed.contains(lessons[i].id),
                    onTap: () => _openLesson(lessons[i]),
                  ),
              ],
            );
          },
        ),
      );
}

class _CoursePathData {
  const _CoursePathData({
    required this.lessons,
    required this.signedIn,
    required this.completed,
  });

  final List<MobileLearningLesson> lessons;
  final bool signedIn;
  final Set<String> completed;
}

class _PathLessonTile extends StatelessWidget {
  const _PathLessonTile({
    required this.lesson,
    required this.number,
    required this.completed,
    required this.locked,
    required this.onTap,
  });

  final MobileLearningLesson lesson;
  final int number;
  final bool completed;
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        child: ListTile(
          leading: CircleAvatar(
            child: Icon(completed ? Icons.check_rounded :
                locked ? Icons.lock_outline : Icons.play_arrow_rounded),
          ),
          title: Text('$number. ${lesson.title}'),
          subtitle: Text(
            '${completed ? 'Completed' : locked ? 'Complete earlier lessons to unlock' : 'Ready'}'
            ' · ${lesson.estimatedMinutes} min · ${lesson.xpReward} XP',
          ),
          trailing: Icon(locked ? Icons.lock_outline : Icons.chevron_right_rounded),
          onTap: locked ? null : onTap,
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
  final Map<String, String> _answers = {};
  int _exerciseIndex = 0;
  bool _submitting = false;
  String? _pendingRequestId;
  bool _restoringPendingAttempt = true;
  MobileLearningAttemptResult? _result;
  String? _message;

  @override
  void initState() {
    super.initState();
    _exercises = widget.repository.getPublishedExercises(widget.lesson.id);
    _restorePendingAttempt();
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
        return Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 8),
          child: Text(text, style: const TextStyle(
              fontSize: 20, fontWeight: FontWeight.bold,
              color: Color(0xFF142B45))),
        );
      case 'paragraph':
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(text, style: const TextStyle(fontSize: 16, height: 1.6)),
        );
      case 'example':
        return Card(
          elevation: 0,
          color: const Color(0xFFF1F3F7),
          child: ListTile(
            title: Text(block['label']?.toString() ?? 'Example'),
            subtitle: Text(text),
          ),
        );
      case 'vocabulary':
        final lukenyeStatus = block['lukenye_status']?.toString() ?? 'pending';
        final lukenyeValue = lukenyeStatus == 'verified'
            ? block['lukenye_text']?.toString() ?? ''
            : 'Awaiting native-speaker verification';
        return Card(
          elevation: 0,
          child: ListTile(
            title: Text(block['term']?.toString() ?? ''),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Luganda reference: ${block['translation']?.toString() ?? 'Not supplied'}'),
                Text('Lukenye: $lukenyeValue${lukenyeStatus == 'verified' ? ' · verified' : ' · pending speaker review'}'),
              ],
            ),
            trailing: const Icon(Icons.volume_off_outlined,
                semanticLabel: 'Pronunciation placeholder'),
          ),
        );
      case 'audio':
        return _LessonAudioBlock(
          title: block['title']?.toString() ?? 'Listen to the recording',
          storagePath: block['storage_path']?.toString() ?? '',
          audioUrl: block['audio_url']?.toString() ?? '',
        );
      case 'image':
        final imageUrl = block['url']?.toString() ?? '';
        final uri = Uri.tryParse(imageUrl);
        if (uri != null && uri.scheme == 'https' && uri.host.isNotEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.network(
                imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const _InfoMessage(
                  text: 'This lesson image is temporarily unavailable.',
                ),
              ),
            ),
          );
        }
        return Card(
          elevation: 0,
          color: const Color(0xFFF1F3F7),
          child: ListTile(
            leading: const Icon(Icons.add_photo_alternate_outlined),
            title: Text(block['alt']?.toString() ?? 'Lesson image placeholder'),
            subtitle: const Text('A learning editor can add or remove this image.'),
          ),
        );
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
            if (_result != null) {
              return _LessonResultView(
                result: _result!,
                exercises: exercises,
                answers: _answers,
                onDone: () => Navigator.of(context).pop(),
              );
            }
            final hasUnsupported = exercises.any((exercise) =>
                !const {'multiple_choice', 'true_false', 'fill_blank', 'sentence_construction', 'listening'}.contains(exercise.type));
            // A listening question without an approved recording must never be
            // answerable or count toward a graded attempt.
            final hasUnavailableListening = exercises.any((exercise) =>
                exercise.type == 'listening' &&
                exercise.audioStoragePath.trim().isEmpty);
            final answeredCount = exercises
                .where((exercise) => (_answers[exercise.id] ?? '').isNotEmpty)
                .length;
            final answerProgress = exercises.isEmpty
                ? 0.0
                : answeredCount / exercises.length;
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (widget.lesson.content.isEmpty)
                  const _InfoMessage(text: 'This lesson has no published reading material.')
                else
                  for (final block in widget.lesson.content) _contentBlock(block),
                if (exercises.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  if (_restoringPendingAttempt)
                    const LinearProgressIndicator(),
                  if (_pendingRequestId != null && _result == null)
                    const _InfoMessage(
                      text: 'An unconfirmed attempt is saved on this device. Retrying uses the same request ID, so a completed server submission will not be counted twice.',
                    ),
                  Card(
                    elevation: 0,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Practice',
                                  style: TextStyle(
                                      fontSize: 19,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF142B45))),
                              Text(
                                '$answeredCount/${exercises.length} answered',
                                style: const TextStyle(
                                    color: Color(0xFF667085),
                                    fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: LinearProgressIndicator(
                              value: answerProgress,
                              minHeight: 8,
                              backgroundColor: const Color(0xFFE8ECF2),
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                  Color(0xFFD6A84F)),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            answeredCount == exercises.length
                                ? 'All questions answered. Submit when you are ready.'
                                : 'Answer each question to complete this practice.',
                            style: const TextStyle(
                                color: Color(0xFF667085), fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_result == null) ...[
                    _ExerciseCard(
                      key: ValueKey(exercises[_exerciseIndex].id),
                      repository: widget.repository,
                      exercise: exercises[_exerciseIndex],
                      selectedId: _answers[exercises[_exerciseIndex].id],
                      enabled: !_submitting &&
                          !_restoringPendingAttempt &&
                          _pendingRequestId == null,
                      onSelected: (value) => setState(() {
                        _answers[exercises[_exerciseIndex].id] = value;
                      }),
                    ),
                    Row(
                      children: [
                        OutlinedButton(
                          onPressed: _exerciseIndex == 0 || _submitting
                              ? null
                              : () => setState(() => _exerciseIndex--),
                          child: const Text('Previous'),
                        ),
                        const Spacer(),
                        Text('Question ${_exerciseIndex + 1} of ${exercises.length}'),
                        const Spacer(),
                        if (_exerciseIndex < exercises.length - 1)
                          FilledButton(
                            onPressed: _submitting ||
                                    _restoringPendingAttempt ||
                                    (_answers[exercises[_exerciseIndex].id] ?? '').isEmpty
                                ? null
                                : () => setState(() => _exerciseIndex++),
                            child: const Text('Next'),
                          ),
                      ],
                    ),
                  ],
                  if (hasUnsupported)
                    const _InfoMessage(
                      text: 'This lesson contains an exercise format not yet supported in this app. Submission is disabled to avoid recording an incomplete attempt.',
                    ),
                  if (hasUnavailableListening)
                    const _InfoMessage(
                      text: 'This lesson includes a listening question, but its approved recording has not been uploaded. Listening answers and lesson submission are disabled until the recording is available.',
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
                            _exerciseIndex != exercises.length - 1 ||
                            hasUnsupported ||
                            hasUnavailableListening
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

/// Results are based on the server's aggregate grade. Explanations are
/// published learning content, not per-question correctness judgments.
class _LessonResultView extends StatelessWidget {
  const _LessonResultView({
    required this.result,
    required this.exercises,
    required this.answers,
    required this.onDone,
  });

  final MobileLearningAttemptResult result;
  final List<MobileLearningExercise> exercises;
  final Map<String, String> answers;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Icon(result.passed ? Icons.emoji_events_outlined : Icons.school_outlined,
              size: 64, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 12),
          Text(result.passed ? 'Lesson passed' : 'Keep practising',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 8),
          Text('${result.score}% · ${result.correctCount}/${result.questionCount} correct',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text('+${result.xpAwarded} XP earned',
              textAlign: TextAlign.center),
          const SizedBox(height: 20),
          FilledButton(onPressed: onDone, child: const Text('Back to lessons')),
          const SizedBox(height: 20),
          Text('Review your answers', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text('Review the published explanations below. Individual correctness is not returned by the grading service.'),
          const SizedBox(height: 12),
          for (final exercise in exercises)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(exercise.prompt,
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Text('Your answer: ${_answerLabel(exercise)}'),
                    if (exercise.explanation.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text('Explanation: ${exercise.explanation}'),
                    ],
                  ],
                ),
              ),
            ),
        ],
      );

  String _answerLabel(MobileLearningExercise exercise) {
    final selected = answers[exercise.id];
    for (final option in exercise.options) {
      if (option.id == selected) return option.label;
    }
    return selected ?? 'No answer';
  }
}

class _LessonAudioBlock extends StatefulWidget {
  const _LessonAudioBlock({
    required this.title,
    required this.storagePath,
    required this.audioUrl,
  });

  final String title;
  final String storagePath;
  final String audioUrl;

  @override
  State<_LessonAudioBlock> createState() => _LessonAudioBlockState();
}

class _LessonAudioBlockState extends State<_LessonAudioBlock> {
  final _player = AudioPlayer();
  late final StreamSubscription<void> _completionSubscription;
  bool _playing = false;

  bool get _hasSource =>
      widget.storagePath.trim().isNotEmpty ||
      widget.audioUrl.trim().startsWith('https://');

  @override
  void initState() {
    super.initState();
    _completionSubscription = _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
  }

  Future<void> _play() async {
    if (_playing) return;
    if (Supabase.instance.client.auth.currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sign in to play approved lesson recordings.')),
      );
      return;
    }
    setState(() => _playing = true);
    try {
      final path = widget.storagePath.trim();
      final directUrl = widget.audioUrl.trim();
      final url = path.isNotEmpty
          ? await Supabase.instance.client.storage
              .from('learning-audio')
              .createSignedUrl(path, 300)
          : directUrl;
      if (!url.startsWith('https://')) {
        throw StateError('No valid audio source is configured.');
      }
      if (!mounted) return;
      await _player.stop();
      await _player.play(UrlSource(url));
    } catch (_) {
      if (!mounted) return;
      setState(() => _playing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This lesson recording is unavailable.')),
      );
    }
  }

  @override
  void dispose() {
    _completionSubscription.cancel();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        color: const Color(0xFFF1F3F7),
        child: ListTile(
          leading: const Icon(Icons.headphones_rounded),
          title: Text(widget.title),
          subtitle: Text(_hasSource
              ? 'Reviewed lesson audio'
              : 'Pronunciation placeholder — add a speaker-approved recording'),
          trailing: IconButton(
            tooltip: _hasSource ? (_playing ? 'Playing' : 'Play recording') : 'Recording not added',
            onPressed: !_hasSource || _playing ? null : _play,
            icon: Icon(_playing ? Icons.graphic_eq : Icons.play_arrow_rounded),
          ),
        ),
      );
}

class _ExerciseCard extends StatefulWidget {
  const _ExerciseCard({
    super.key,
    required this.exercise,
    required this.repository,
    required this.selectedId,
    required this.enabled,
    required this.onSelected,
  });

  final MobileLearningExercise exercise;
  final LearningRepository repository;
  final String? selectedId;
  final bool enabled;
  final ValueChanged<String> onSelected;

  @override
  State<_ExerciseCard> createState() => _ExerciseCardState();
}

class _ExerciseCardState extends State<_ExerciseCard> {
  bool? _correct;
  bool _checking = false;
  String? _error;
  final List<String> _tokens = [];
  final _input = TextEditingController();

  @override
  void initState() {
    super.initState();
    _input.text = widget.selectedId ?? '';
    if (widget.exercise.type == 'sentence_construction' &&
        (widget.selectedId ?? '').isNotEmpty) {
      _tokens.addAll(widget.selectedId!.split(' '));
    }
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _change(String value) {
    setState(() {
      _correct = null;
      _error = null;
    });
    widget.onSelected(value);
  }

  Future<void> _check() async {
    final answer = widget.selectedId ?? '';
    if (answer.trim().isEmpty) return;
    setState(() { _checking = true; _error = null; });
    try {
      final correct = await widget.repository.checkExercise(widget.exercise.id, answer);
      if (mounted) setState(() => _correct = correct);
    } catch (_) {
      if (mounted) setState(() => _error =
          'Could not check this answer. Sign in, verify your account eligibility, and retry.');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final exercise = widget.exercise;
    final hasListeningAudio = exercise.audioStoragePath.trim().isNotEmpty;
    final editable = widget.enabled && !_checking &&
        (exercise.type != 'listening' || hasListeningAudio);
    final sentence = exercise.type == 'sentence_construction';
    final blank = exercise.type == 'fill_blank';
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(exercise.prompt, style: const TextStyle(
                fontWeight: FontWeight.w600, fontSize: 16)),
            const SizedBox(height: 8),
            if (exercise.type == 'listening') ...[
              _LessonAudioBlock(title: 'Listen to the recording',
                storagePath: exercise.audioStoragePath, audioUrl: ''),
              if (!hasListeningAudio)
                const _InfoMessage(
                  text: 'This question is locked until a speaker-approved recording is added.',
                ),
            ],
            if (blank)
              TextField(
                controller: _input,
                enabled: editable,
                decoration: const InputDecoration(labelText: 'Your answer'),
                onChanged: (value) => _change(value.trim()),
              )
            else if (sentence) ...[
              Text(_tokens.isEmpty ? 'Select words in order' : _tokens.map((id) {
                for (final option in exercise.options) {
                  if (option.id == id) return option.label;
                }
                return id;
              }).join(' ')),
              Wrap(spacing: 8, children: [
                for (final option in exercise.options)
                  ActionChip(
                    label: Text(option.label),
                    onPressed: !editable || _tokens.contains(option.id) ? null : () {
                      setState(() => _tokens.add(option.id));
                      _change(_tokens.join(' '));
                    },
                  ),
              ]),
              TextButton(onPressed: !editable || _tokens.isEmpty ? null : () {
                setState(() => _tokens.removeLast());
                _change(_tokens.join(' '));
              }, child: const Text('Undo last word')),
            ] else
              for (final option in exercise.options)
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  value: option.id,
                  groupValue: widget.selectedId,
                  onChanged: editable ? (value) {
                    if (value != null) _change(value);
                  } : null,
                  title: Text(option.label),
                ),
            if (_correct != null) ...[
              Text(_correct! ? 'Correct!' : 'Not quite. Try again.',
                style: TextStyle(fontWeight: FontWeight.bold,
                  color: _correct! ? Colors.green.shade700 : Colors.red.shade700)),
              if (exercise.explanation.isNotEmpty)
                Text('Explanation: ${exercise.explanation}'),
            ],
            if (_error != null) Text(_error!),
            if (widget.enabled && (exercise.type != 'listening' || hasListeningAudio))
              OutlinedButton(
                onPressed: _checking || (widget.selectedId ?? '').trim().isEmpty
                    ? null : _check,
                child: Text(_checking ? 'Checking…' : 'Check answer'),
              ),
          ],
        ),
      ),
    );
  }
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({required this.course, required this.onTap});

  final MobileLearningCourse course;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 12),
        child: ListTile(
          contentPadding: const EdgeInsets.all(16),
          leading: const CircleAvatar(
            child: Icon(Icons.translate_rounded, color: Color(0xFF142B45)),
          ),
          title: Text(course.title,
              style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text(course.description.isEmpty
              ? course.level
              : '${course.description}\n${course.level}'),
          isThreeLine: course.description.isNotEmpty,
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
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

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
import '../widgets/published_admin_media_section.dart';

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
          Text('Learn Lukenye',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.primary)),
          const SizedBox(height: 6),
          Text('Courses published by the Bakenye learning team.',
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const PublishedAdminMediaSection(area: 'learn'),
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
  late Future<List<MobileLearningLesson>> _lessons;

  @override
  void initState() {
    super.initState();
    _lessons = widget.repository.getPublishedLessons(widget.course.id);
  }

  Future<void> _openLesson(
    MobileLearningLesson requestedLesson,
    List<MobileLearningLesson> lessons,
  ) async {
    var lessonToOpen = requestedLesson;
    if (Supabase.instance.client.auth.currentUser != null) {
      try {
        final progress = await widget.repository.getMyProgress();
        final completedLessonIds = progress
            .where((item) => item.completedAt != null)
            .map((item) => item.lessonId)
            .toSet();
        final courseIsReviewed =
            (widget.course.reviewStatus == 'approved' && !widget.course.isDemo) ||
            (widget.course.reviewStatus == 'demo' && widget.course.isDemo);
        final earlierLessons = lessons
            .where((item) =>
                courseIsReviewed &&
                item.order < requestedLesson.order &&
                item.isDemo == widget.course.isDemo &&
                ((item.reviewStatus == 'approved' && !item.isDemo) ||
                    (item.reviewStatus == 'demo' && item.isDemo)))
            .toList()
          ..sort((a, b) => a.order.compareTo(b.order));
        for (final earlierLesson in earlierLessons) {
          if (!completedLessonIds.contains(earlierLesson.id)) {
            lessonToOpen = earlierLesson;
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Complete "${earlierLesson.title}" before continuing. Opening it now.',
                  ),
                ),
              );
            }
            break;
          }
        }
      } catch (error, stackTrace) {
        // Keep browsing available if progress cannot be loaded. The server
        // remains authoritative and the lesson page explains any rejection.
        debugPrint('Could not load course prerequisites: $error\n$stackTrace');
      }
    }
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PublishedLessonPage(
          lesson: lessonToOpen,
          repository: widget.repository,
        ),
      ),
    );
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
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.course.level.toUpperCase(),
                          style: TextStyle(color: Theme.of(context).colorScheme.onPrimaryContainer,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(height: 10),
                      Text(widget.course.title,
                          style: TextStyle(color: Theme.of(context).colorScheme.onPrimaryContainer,
                              fontSize: 23, fontWeight: FontWeight.bold)),
                      if (widget.course.description.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(widget.course.description,
                            style: TextStyle(color: Theme.of(context).colorScheme.onPrimaryContainer)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                for (final lesson in lessons)
                  Card(
                    elevation: 0,
                    child: ListTile(
                      leading: Icon(Icons.play_circle_outline_rounded,
                          color: Theme.of(context).colorScheme.primary),
                      title: Text(lesson.title),
                      subtitle: Text(
                        lesson.summary.isEmpty
                            ? '${lesson.estimatedMinutes} min · ${lesson.xpReward} XP'
                            : '${lesson.summary}\n${lesson.estimatedMinutes} min · ${lesson.xpReward} XP',
                      ),
                      isThreeLine: lesson.summary.isNotEmpty,
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _openLesson(lesson, lessons),
                    ),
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
  final Map<String, String> _answers = {};
  bool _submitting = false;
  String? _pendingRequestId;
  String? _pendingUserId;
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
      if (Supabase.instance.client.auth.currentUser?.id != userId) {
        setState(() {
          _message = 'Your account changed while this saved attempt was loading. Reopen the lesson under the correct account.';
          _restoringPendingAttempt = false;
        });
        return;
      }
      setState(() {
        if (pending != null) {
          _pendingUserId = userId;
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
    final userId = Supabase.instance.client.auth.currentUser!.id;
    if (_pendingRequestId != null && _pendingUserId != userId) {
      setState(() => _message =
          'This saved attempt belongs to a different account. Reopen the lesson after signing back into the account that started it.');
      return;
    }
    setState(() {
      _submitting = true;
      _message = null;
    });
    var answersPersisted = false;
    try {
      _pendingRequestId ??= LearningRepository.createRequestId();
      _pendingUserId = userId;
      await PendingLearningAttemptStore.save(
        userId: userId,
        lessonId: widget.lesson.id,
        requestId: _pendingRequestId!,
        answers: Map<String, String>.from(_answers),
      );
      answersPersisted = true;
      // Auth can change while the local persistence write is awaiting.
      // Never submit one account's saved attempt under another account's session.
      if (Supabase.instance.client.auth.currentUser?.id != userId) {
        if (mounted) {
          setState(() => _message =
              'Your account changed while this attempt was being saved. The attempt remains stored for the original account; sign back into that account to retry.');
        }
        return;
      }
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
        if (mounted) {
          setState(() {
            _pendingRequestId = null;
            _pendingUserId = null;
          });
        }
      } catch (_) {
        // Keep the saved idempotency key; replaying it cannot double-count.
      }
    } on PostgrestException catch (error, stackTrace) {
      debugPrint(
        'Learning attempt rejected by Supabase '
        '(${error.code ?? 'unknown'}): ${error.message}\n$stackTrace',
      );
      if (mounted) {
        final isPrerequisiteError = error.code == '55000' ||
            error.message.toLowerCase().contains('previous lesson');
        setState(() => _message = isPrerequisiteError
            ? 'This lesson is locked until you pass the earlier lesson in this course. Your answers are saved. Return to the course and complete the first unfinished lesson, then retry here.'
            : answersPersisted
                ? 'The learning server rejected this submission (code ${error.code ?? 'unknown'}). Your answers are saved on this device; retry later or share this code with support.'
                : 'This device could not save your answers, so the submission was not sent. Check device storage and try again.');
      }
    } catch (error, stackTrace) {
      debugPrint('Learning attempt submission failed: $error\\n$stackTrace');
      if (mounted) {
        setState(() => _message = !answersPersisted
            ? 'This device could not save your answers, so the submission was not sent. Check device storage and try again.'
            : 'Submission failed (${error.runtimeType}). Your answers are saved on this device. Check the app connection and retry.');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _discardPendingAttempt() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    if (_pendingUserId != null && _pendingUserId != userId) {
      setState(() => _message =
          'Sign back into the account that started this attempt before discarding it.');
      return;
    }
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
      _pendingUserId = null;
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
          child: Text(text, style: TextStyle(
              fontSize: 20, fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.primary)),
        );
      case 'paragraph':
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(text, style: const TextStyle(fontSize: 16, height: 1.6)),
        );
      case 'example':
        return Card(
          elevation: 0,
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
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
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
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
            const supportedTypes = {
              'multiple_choice',
              'true_false',
              'fill_in_the_blank',
              'short_answer',
            };
            final hasUnsupported = exercises.any(
                (exercise) => !supportedTypes.contains(exercise.type));
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                PublishedAdminMediaSection(
                  area: 'learn',
                  targetRecordId: widget.lesson.id,
                ),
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
                  Text('Practice',
                      style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.primary)),
                  const SizedBox(height: 10),
                  for (final exercise in exercises)
                    _ExerciseCard(
                      exercise: exercise,
                      selectedId: _answers[exercise.id],
                      feedback: _result?.feedback[exercise.id] as Map?,
                      enabled: _result == null &&
                          !_submitting &&
                          !_restoringPendingAttempt &&
                          _pendingRequestId == null,
                      onSelected: (value) => setState(() {
                        _answers[exercise.id] = value;
                      }),
                    ),
                  if (hasUnsupported)
                    const _InfoMessage(
                      text: 'This lesson contains an exercise format not yet supported in the app. Submission is disabled to avoid recording an incomplete attempt.',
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
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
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

class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard({
    required this.exercise,
    required this.selectedId,
    required this.enabled,
    required this.onSelected,
    this.feedback,
  });

  final MobileLearningExercise exercise;
  final String? selectedId;
  final bool enabled;
  final ValueChanged<String> onSelected;
  final Map? feedback;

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
              if (exercise.type == 'fill_in_the_blank' ||
                  exercise.type == 'short_answer')
                TextFormField(
                  key: ValueKey('answer-${exercise.id}'),
                  initialValue: selectedId ?? '',
                  enabled: enabled,
                  onChanged: onSelected,
                  decoration: InputDecoration(
                    labelText: exercise.type == 'fill_in_the_blank'
                        ? 'Your answer'
                        : 'Write your answer',
                    border: const OutlineInputBorder(),
                  ),
                )
              else
                for (final option in exercise.options)
                  RadioListTile<String>(
                    contentPadding: EdgeInsets.zero,
                    value: option.id,
                    groupValue: selectedId,
                    onChanged: enabled
                        ? (value) {
                            if (value != null) onSelected(value);
                          }
                        : null,
                    title: Text(option.label),
                  ),
              if (feedback != null) ...[
                const SizedBox(height: 8),
                Text(feedback!['correct'] == true ? 'Correct' : 'Incorrect',
                  style: TextStyle(fontWeight: FontWeight.bold,
                    color: feedback!['correct'] == true
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.error)),
                if ((feedback!['explanation']?.toString() ?? '').isNotEmpty)
                  Text(feedback!['explanation'].toString()),
              ],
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
        child: ListTile(
          contentPadding: const EdgeInsets.all(16),
          leading: CircleAvatar(
            child: Icon(Icons.translate_rounded, color: Theme.of(context).colorScheme.primary),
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
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.5)),
      );
}

class _InfoMessage extends StatelessWidget {
  const _InfoMessage({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.secondaryContainer,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Text(text,
            style: TextStyle(color: Theme.of(context).colorScheme.onSecondaryContainer, height: 1.45)),
      );
}

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_vocabulary_page.dart';

class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage({super.key});

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage> {
  SupabaseClient get db => Supabase.instance.client;
  late Future<_LearningAdminData> _data = _load();

  Future<_LearningAdminData> _load() async {
    final user = db.auth.currentUser;
    if (user == null) return const _LearningAdminData(allowed: false);
    final profile = await db.from('profiles').select('role,status')
        .eq('id', user.id).maybeSingle();
    final allowed = profile != null &&
        ['admin', 'super_admin', 'historian'].contains(profile['role']) &&
        profile['status'] == 'active';
    if (!allowed) return const _LearningAdminData(allowed: false);
    final rows = await db.from('learning_courses')
        .select('id,slug,title,description,level,status,review_status,is_demo,sort_order')
        .eq('is_demo', false)
        .order('sort_order').order('title');
    return _LearningAdminData(
      allowed: true,
      courses: rows.map((row) => Map<String, dynamic>.from(row)).toList(),
    );
  }

  void _refresh() {
    if (mounted) setState(() => _data = _load());
  }

  void _notice(String message) {
    if (mounted) ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _slug(String value) {
    final base = value.trim().toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final prefix = base.isEmpty ? 'course' : base;
    return '$prefix-${DateTime.now().millisecondsSinceEpoch}';
  }

  String _lessonSubtitle(Map<String, dynamic> lesson) {
    final status = lesson['status']?.toString() ?? 'draft';
    final review = lesson['review_status']?.toString() ?? 'pending';
    final xp = lesson['xp_reward']?.toString() ?? '0';
    return '$status · review: $review · $xp XP';
  }

  String _courseSubtitle(Map<String, dynamic> course) {
    final level = course['level']?.toString() ?? 'beginner';
    final status = course['status']?.toString() ?? 'draft';
    final review = course['review_status']?.toString() ?? 'pending';
    return '$level · $status · review: $review';
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Required' : null;

  Future<void> _createCourse() async {
    final title = TextEditingController();
    final description = TextEditingController();
    var level = 'beginner';
    final form = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: const Text('Create course draft'),
          content: Form(
            key: form,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(controller: title, decoration: const InputDecoration(labelText: 'Course title'), validator: _required),
              TextFormField(controller: description, decoration: const InputDecoration(labelText: 'Description'), maxLines: 3),
              DropdownButtonFormField<String>(
                value: level,
                decoration: const InputDecoration(labelText: 'Level'),
                items: const [
                  DropdownMenuItem(value: 'beginner', child: Text('Beginner')),
                  DropdownMenuItem(value: 'intermediate', child: Text('Intermediate')),
                  DropdownMenuItem(value: 'advanced', child: Text('Advanced')),
                ],
                onChanged: (value) => setDialog(() => level = value ?? level),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(dialogContext, true);
            }, child: const Text('Create draft')),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      try {
        await db.from('learning_courses').insert({
          'slug': _slug(title.text),
          'title': title.text.trim(),
          'description': description.text.trim(),
          'level': level,
          'created_by': db.auth.currentUser?.id,
          'is_demo': false,
        });
        _notice('Course draft created.');
        _refresh();
      } on PostgrestException catch (error) {
        _notice('Could not create course: ${error.message}');
      }
    }
    title.dispose();
    description.dispose();
  }

  Future<void> _editCourse(Map<String, dynamic> course) async {
    final title = TextEditingController(text: course['title']?.toString() ?? '');
    final description = TextEditingController(text: course['description']?.toString() ?? '');
    var level = course['level']?.toString() ?? 'beginner';
    final form = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: const Text('Edit course'),
          content: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(controller: title, decoration: const InputDecoration(labelText: 'Course title'), validator: _required),
            TextFormField(controller: description, decoration: const InputDecoration(labelText: 'Description'), maxLines: 3),
            DropdownButtonFormField<String>(
              value: level,
              decoration: const InputDecoration(labelText: 'Level'),
              items: const [
                DropdownMenuItem(value: 'beginner', child: Text('Beginner')),
                DropdownMenuItem(value: 'intermediate', child: Text('Intermediate')),
                DropdownMenuItem(value: 'advanced', child: Text('Advanced')),
              ],
              onChanged: (value) => setDialog(() => level = value ?? level),
            ),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(dialogContext, true);
            }, child: const Text('Save changes')),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      try {
        await db.from('learning_courses').update({
          'slug': _slug(title.text),
          'title': title.text.trim(),
          'description': description.text.trim(),
          'level': level,
          'status': 'draft',
          'published_at': null,
          'review_status': 'pending',
          'is_demo': false,
        }).eq('id', course['id']);
        _notice('Course updated.');
        _refresh();
      } on PostgrestException catch (error) {
        _notice('Could not update course: ${error.message}');
      }
    }
    title.dispose();
    description.dispose();
  }

  Future<void> _createLesson(Map<String, dynamic> course) async {
    final title = TextEditingController();
    final summary = TextEditingController();
    final reading = TextEditingController();
    final audioPath = TextEditingController();
    final form = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('New lesson · ${course['title']}'),
        content: Form(key: form, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(controller: title, decoration: const InputDecoration(labelText: 'Lesson title'), validator: _required),
          TextFormField(controller: summary, decoration: const InputDecoration(labelText: 'Summary')),
          TextFormField(controller: reading, decoration: const InputDecoration(labelText: 'Lesson reading/content'), maxLines: 5),
          TextFormField(
            controller: audioPath,
            decoration: const InputDecoration(
              labelText: 'Private learning-audio Storage path (optional)',
              helperText: 'Upload a reviewed recording first, then paste its object path.',
            ),
          ),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            if (form.currentState!.validate()) Navigator.pop(dialogContext, true);
          }, child: const Text('Create draft')),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        final prior = await db.from('learning_lessons').select('lesson_order')
            .eq('course_id', course['id']).order('lesson_order', ascending: false).limit(1);
        final order = prior.isEmpty ? 1 : (prior.first['lesson_order'] as num).toInt() + 1;
        final text = reading.text.trim();
        await db.from('learning_lessons').insert({
          'course_id': course['id'],
          'slug': _slug(title.text),
          'title': title.text.trim(),
          'summary': summary.text.trim(),
          'lesson_order': order,
          'estimated_minutes': 5,
          'xp_reward': 10,
          'content': [
            if (text.isNotEmpty) {'type': 'paragraph', 'text': text},
            if (audioPath.text.trim().isNotEmpty)
              {
                'type': 'audio',
                'title': 'Listen to the reviewed recording',
                'storage_path': audioPath.text.trim(),
              },
          ],
          'created_by': db.auth.currentUser?.id,
          'is_demo': false,
        });
        _notice('Lesson draft created.');
        _refresh();
      } on PostgrestException catch (error) {
        _notice('Could not create lesson: ${error.message}');
      }
    }
    title.dispose();
    summary.dispose();
    reading.dispose();
    audioPath.dispose();
  }

  Future<void> _editLesson(Map<String, dynamic> lesson) async {
    final title = TextEditingController(text: lesson['title']?.toString() ?? '');
    final summary = TextEditingController(text: lesson['summary']?.toString() ?? '');
    final existingBlocks = (lesson['content'] as List? ?? const [])
        .whereType<Map>()
        .map((block) => Map<String, dynamic>.from(block))
        .toList(growable: false);
    final retainedBlocks = existingBlocks
        .where((block) => !['paragraph', 'audio', 'image', 'vocabulary'].contains(block['type']))
        .toList(growable: false);
    final vocabularyBlocks = existingBlocks
        .where((block) => block['type'] == 'vocabulary')
        .toList(growable: false);
    final headingBlocks = retainedBlocks
        .where((block) => block['type'] == 'heading')
        .toList(growable: false);
    final otherBlocks = retainedBlocks
        .where((block) => block['type'] != 'heading')
        .toList(growable: false);
    final content = existingBlocks
        .where((block) => block['type'] == 'paragraph')
        .map((block) => block['text']?.toString() ?? '')
        .where((text) => text.isNotEmpty)
        .join('\n\n');
    final audioBlocks = existingBlocks
        .where((block) => block['type'] == 'audio')
        .toList(growable: false);
    final imageBlocks = existingBlocks
        .where((block) => block['type'] == 'image')
        .toList(growable: false);
    final audioBlock = audioBlocks.isEmpty ? null : audioBlocks.first;
    final imageBlock = imageBlocks.isEmpty ? null : imageBlocks.first;
    final reading = TextEditingController(text: content);
    final vocabularyText = TextEditingController(
      text: vocabularyBlocks.map((block) {
        final storedLukenye = block['lukenye_text']?.toString() ?? '';
        final lukenye = storedLukenye == 'Awaiting native-speaker verification'
            ? ''
            : storedLukenye;
        final status = block['lukenye_status']?.toString() ?? 'pending';
        return '${block['term'] ?? ''} | ${block['translation'] ?? ''} | $lukenye | $status';
      }).join('\n'),
    );
    final audioPath = TextEditingController(
      text: audioBlock?['storage_path']?.toString() ?? '',
    );
    final imageUrl = TextEditingController(
      text: imageBlock?['url']?.toString() ?? '',
    );
    var includeAudio = audioBlock != null;
    var includeImage = imageBlock != null;
    final form = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Edit lesson'),
          content: Form(key: form, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(controller: title, decoration: const InputDecoration(labelText: 'Lesson title'), validator: _required),
            TextFormField(controller: summary, decoration: const InputDecoration(labelText: 'Summary')),
            TextFormField(controller: reading, decoration: const InputDecoration(labelText: 'Lesson reading/content'), maxLines: 6),
            TextFormField(
              controller: vocabularyText,
              decoration: const InputDecoration(
                labelText: 'Vocabulary cards · one per line',
                helperText: 'Format: English | Luganda reference | Lukenye | verified (optional). Leave Lukenye blank until a speaker confirms it. Remove a line to remove a card.',
                alignLabelWithHint: true,
              ),
              maxLines: 5,
              validator: (value) {
                for (final line in (value ?? '').split('\n')) {
                  if (line.trim().isEmpty) continue;
                  final parts = line.split('|');
                  if (parts.length < 2 || parts.first.trim().isEmpty) {
                    return 'Use English | Luganda reference | Lukenye | verified';
                  }
                }
                return null;
              },
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: includeImage,
              onChanged: (value) => setDialogState(() => includeImage = value ?? false),
              title: const Text('Include an image or editable image placeholder'),
              controlAffinity: ListTileControlAffinity.leading,
            ),
            if (includeImage)
              TextFormField(
                controller: imageUrl,
                decoration: const InputDecoration(
                  labelText: 'HTTPS image URL (optional)',
                  helperText: 'Leave blank to show an image placeholder. Clear the checkbox to remove it.',
                ),
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (text.isEmpty) return null;
                  final uri = Uri.tryParse(text);
                  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
                    return 'Use a valid HTTPS image URL';
                  }
                  return null;
                },
              ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: includeAudio,
              onChanged: (value) => setDialogState(() => includeAudio = value ?? false),
              title: const Text('Include pronunciation audio or an editable placeholder'),
              controlAffinity: ListTileControlAffinity.leading,
            ),
            if (includeAudio)
              TextFormField(
                controller: audioPath,
                decoration: const InputDecoration(
                  labelText: 'Private learning-audio Storage path (optional)',
                  helperText: 'Leave blank until a reviewed speaker recording is uploaded. Clear the checkbox to remove it.',
                ),
              ),
          ]))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(dialogContext, true);
            }, child: const Text('Save changes')),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      try {
        final text = reading.text.trim();
        final image = imageUrl.text.trim();
        final updatedVocabulary = vocabularyText.text
            .split('\n')
            .map((line) => line.trim())
            .where((line) => line.isNotEmpty)
            .map((line) {
              final parts = line.split('|').map((part) => part.trim()).toList();
              final lukenye = parts.length > 2 ? parts[2] : '';
              final verified = parts.length > 3 && parts[3].toLowerCase() == 'verified';
              return <String, dynamic>{
                'type': 'vocabulary',
                'term': parts[0],
                'translation': parts[1],
                'lukenye_text': verified && lukenye.isNotEmpty
                    ? lukenye
                    : 'Awaiting native-speaker verification',
                'lukenye_status': verified && lukenye.isNotEmpty ? 'verified' : 'pending',
                'reference_language': 'Luganda',
                'reference_status': 'temporary',
              };
            })
            .toList(growable: false);
        await db.from('learning_lessons').update({
          'slug': _slug(title.text),
          'title': title.text.trim(),
          'summary': summary.text.trim(),
          'content': [
            ...headingBlocks,
            if (text.isNotEmpty) {'type': 'paragraph', 'text': text},
            ...updatedVocabulary,
            ...otherBlocks,
            if (includeImage)
              {
                'type': 'image',
                'alt': image.isEmpty
                    ? 'Image placeholder — add a reviewed lesson illustration.'
                    : 'Lesson illustration',
                if (image.isNotEmpty) 'url': image,
              },
            if (includeAudio)
              {
                'type': 'audio',
                'title': 'Pronunciation recording',
                'storage_path': audioPath.text.trim(),
              },
          ],
          'status': 'draft',
          'published_at': null,
          'review_status': 'pending',
          'is_demo': false,
        }).eq('id', lesson['id']);
        _notice('Lesson updated and returned to review.');
        _refresh();
      } on PostgrestException catch (error) {
        _notice('Could not update lesson: ${error.message}');
      }
    }
    title.dispose();
    summary.dispose();
    reading.dispose();
    vocabularyText.dispose();
    audioPath.dispose();
    imageUrl.dispose();
  }

  Future<void> _saveTextExercise(String lessonId, {Map<String, dynamic>? exercise}) async {
    try {
      String answer = '';
      if (exercise != null) {
        final key = await db.from('learning_answer_keys').select('correct_answer')
            .eq('exercise_id', exercise['id']).maybeSingle();
        if (key == null) {
          _notice('This exercise has no protected answer key.');
          return;
        }
        answer = key['correct_answer']?.toString() ?? '';
      }
      if (!mounted) return;
      final prompt = TextEditingController(text: exercise?['prompt']?.toString() ?? '');
      final correct = TextEditingController(text: answer);
      final explanation = TextEditingController(text: exercise?['explanation']?.toString() ?? '');
      var type = exercise?['exercise_type']?.toString() ?? 'fill_blank';
      final form = GlobalKey<FormState>();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialog) => AlertDialog(
            title: Text(exercise == null ? 'Add text-answer exercise' : 'Edit text-answer exercise'),
            content: Form(key: form, child: SingleChildScrollView(child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: type,
                  decoration: const InputDecoration(labelText: 'Exercise type'),
                  items: const [
                    DropdownMenuItem(value: 'fill_blank', child: Text('Fill in the blank')),
                    DropdownMenuItem(value: 'short_answer', child: Text('Short answer')),
                  ],
                  onChanged: (value) => setDialog(() => type = value ?? type),
                ),
                TextFormField(controller: prompt, validator: _required,
                  decoration: const InputDecoration(labelText: 'Question (use ___ for a blank)')),
                TextFormField(controller: correct, validator: _required,
                  decoration: const InputDecoration(labelText: 'Accepted answer')),
                TextFormField(controller: explanation, maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Explanation')),
                const Padding(padding: EdgeInsets.only(top: 8), child: Text(
                  'Grading ignores case and repeated whitespace. One accepted answer is stored privately.',
                  style: TextStyle(fontSize: 12),
                )),
              ],
            ))),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
              FilledButton(onPressed: () {
                if (form.currentState!.validate()) Navigator.pop(dialogContext, true);
              }, child: const Text('Save draft')),
            ],
          ),
        ),
      );
      if (confirmed == true) {
        await db.rpc('admin_save_text_learning_exercise', params: {
          'p_lesson_id': lessonId,
          'p_exercise_id': exercise?['id'],
          'p_exercise_type': type,
          'p_prompt': prompt.text.trim(),
          'p_answer': correct.text.trim(),
          'p_explanation': explanation.text.trim(),
        });
        _notice('Text exercise saved. Lesson returned to review.');
        _refresh();
      }
      prompt.dispose();
      correct.dispose();
      explanation.dispose();
    } on PostgrestException catch (error) {
      _notice('Could not save text exercise: ${error.message}');
    }
  }

  Future<void> _createExercise(Map<String, dynamic> lesson) async {
    final prompt = TextEditingController();
    final options = List.generate(4, (_) => TextEditingController());
    final explanation = TextEditingController();
    var exerciseType = 'multiple_choice';
    var correct = 'a';
    final form = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: Text('Exercise · ${lesson['title']}'),
          content: Form(
            key: form,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    value: exerciseType,
                    decoration: const InputDecoration(labelText: 'Exercise type'),
                    items: const [
                      DropdownMenuItem(value: 'multiple_choice', child: Text('Multiple choice')),
                      DropdownMenuItem(value: 'true_false', child: Text('True / false')),
                    ],
                    onChanged: (value) => setDialog(() {
                      exerciseType = value ?? exerciseType;
                      correct = exerciseType == 'true_false' ? 'true' : 'a';
                    }),
                  ),
                  TextFormField(
                    controller: prompt,
                    decoration: const InputDecoration(labelText: 'Question'),
                    validator: _required,
                  ),
                  if (exerciseType == 'multiple_choice') ...[
                    for (var i = 0; i < options.length; i++)
                      TextFormField(
                        controller: options[i],
                        decoration: InputDecoration(
                          labelText: 'Option ${String.fromCharCode(65 + i)}',
                        ),
                        validator: _required,
                      ),
                  ] else
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text('Learners will choose True or False.'),
                    ),
                  DropdownButtonFormField<String>(
                    key: ValueKey(exerciseType),
                    value: correct,
                    decoration: const InputDecoration(labelText: 'Correct answer'),
                    items: exerciseType == 'true_false'
                        ? const [
                            DropdownMenuItem(value: 'true', child: Text('True')),
                            DropdownMenuItem(value: 'false', child: Text('False')),
                          ]
                        : const [
                            DropdownMenuItem(value: 'a', child: Text('A')),
                            DropdownMenuItem(value: 'b', child: Text('B')),
                            DropdownMenuItem(value: 'c', child: Text('C')),
                            DropdownMenuItem(value: 'd', child: Text('D')),
                          ],
                    onChanged: (value) => setDialog(() => correct = value ?? correct),
                  ),
                  TextFormField(
                    controller: explanation,
                    decoration: const InputDecoration(labelText: 'Explanation'),
                    maxLines: 2,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'The answer key is stored separately and is never sent to learners. Authentic Lukenye content must be speaker-reviewed before publication.',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) {
                  Navigator.pop(dialogContext, true);
                }
              },
              child: const Text('Save exercise draft'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      try {
        final exerciseOptions = exerciseType == 'true_false'
            ? [
                {'id': 'true', 'label': 'True'},
                {'id': 'false', 'label': 'False'},
              ]
            : [
                for (var i = 0; i < options.length; i++)
                  {
                    'id': String.fromCharCode(97 + i),
                    'label': options[i].text.trim(),
                  },
              ];
        await db.rpc('admin_create_learning_exercise', params: {
          'p_lesson_id': lesson['id'],
          'p_exercise_type': exerciseType,
          'p_prompt': prompt.text.trim(),
          'p_options': exerciseOptions,
          'p_correct_answer': correct,
          'p_explanation': explanation.text.trim(),
          'p_points': 1,
        });
        _notice('Exercise and protected answer key saved. Lesson returned to review.');
        _refresh();
      } on PostgrestException catch (error) {
        _notice('Could not save exercise: ${error.message}');
      }
    }
    prompt.dispose();
    explanation.dispose();
    for (final controller in options) {
      controller.dispose();
    }
  }

  String _exerciseTitle(Map<String, dynamic> exercise) {
    final order = exercise['exercise_order']?.toString() ?? '';
    final prompt = exercise['prompt']?.toString() ?? '';
    return '$order. $prompt';
  }

  String _exerciseSubtitle(Map<String, dynamic> exercise) {
    final type = exercise['exercise_type']?.toString() ?? 'exercise';
    final points = exercise['points']?.toString() ?? '1';
    final rows = exercise['options'] as List? ?? const [];
    final labels = rows.whereType<Map>()
        .map((option) => option['label']?.toString() ?? '')
        .where((label) => label.isNotEmpty)
        .join(' · ');
    return '$type · $points point(s)\n$labels';
  }

  Future<void> _editExercise(Map<String, dynamic> exercise) async {
    final exerciseType = exercise['exercise_type']?.toString() ?? '';
    if (!['multiple_choice', 'true_false'].contains(exerciseType)) {
      _notice('This exercise type is not editable in the current authoring tool yet.');
      return;
    }
    try {
      final key = await db.from('learning_answer_keys')
          .select('correct_answer')
          .eq('exercise_id', exercise['id'])
          .maybeSingle();
      if (key == null) {
        _notice('This exercise has no protected answer key. Recreate it before publishing.');
        return;
      }
      final existingOptions = exercise['options'] as List? ?? const [];
      final options = List.generate(4, (index) {
        final label = index < existingOptions.length && existingOptions[index] is Map
            ? (existingOptions[index] as Map)['label']?.toString() ?? ''
            : '';
        return TextEditingController(text: label);
      });
      final prompt = TextEditingController(text: exercise['prompt']?.toString() ?? '');
      final explanation = TextEditingController(text: exercise['explanation']?.toString() ?? '');
      final form = GlobalKey<FormState>();
      final savedAnswer = key['correct_answer']?.toString() ?? 'a';
      var correct = exerciseType == 'true_false'
          ? (['true', 'false'].contains(savedAnswer) ? savedAnswer : 'true')
          : (['a', 'b', 'c', 'd'].contains(savedAnswer) ? savedAnswer : 'a');
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialog) => AlertDialog(
            title: const Text('Edit exercise'),
            content: Form(
              key: form,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: prompt,
                      decoration: const InputDecoration(labelText: 'Question'),
                      validator: _required,
                    ),
                    if (exerciseType == 'multiple_choice') ...[
                      for (var i = 0; i < options.length; i++)
                        TextFormField(
                          controller: options[i],
                          decoration: InputDecoration(
                            labelText: 'Option ${String.fromCharCode(65 + i)}',
                          ),
                          validator: _required,
                        ),
                    ] else
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('Learners will choose True or False.'),
                      ),
                    DropdownButtonFormField<String>(
                      value: correct,
                      decoration: const InputDecoration(labelText: 'Correct answer'),
                      items: exerciseType == 'true_false'
                          ? const [
                              DropdownMenuItem(value: 'true', child: Text('True')),
                              DropdownMenuItem(value: 'false', child: Text('False')),
                            ]
                          : const [
                              DropdownMenuItem(value: 'a', child: Text('A')),
                              DropdownMenuItem(value: 'b', child: Text('B')),
                              DropdownMenuItem(value: 'c', child: Text('C')),
                              DropdownMenuItem(value: 'd', child: Text('D')),
                            ],
                      onChanged: (value) => setDialog(() => correct = value ?? correct),
                    ),
                    TextFormField(
                      controller: explanation,
                      decoration: const InputDecoration(labelText: 'Explanation'),
                      maxLines: 2,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (form.currentState!.validate()) {
                    Navigator.pop(dialogContext, true);
                  }
                },
                child: const Text('Save changes'),
              ),
            ],
          ),
        ),
      );
      if (confirmed == true) {
        final exerciseOptions = exerciseType == 'true_false'
            ? [
                {'id': 'true', 'label': 'True'},
                {'id': 'false', 'label': 'False'},
              ]
            : [
                for (var i = 0; i < options.length; i++)
                  {
                    'id': String.fromCharCode(97 + i),
                    'label': options[i].text.trim(),
                  },
              ];
        await db.rpc('admin_update_learning_exercise', params: {
          'p_exercise_id': exercise['id'],
          'p_exercise_type': exerciseType,
          'p_prompt': prompt.text.trim(),
          'p_options': exerciseOptions,
          'p_correct_answer': correct,
          'p_explanation': explanation.text.trim(),
          'p_points': (exercise['points'] as num?)?.toInt() ?? 1,
        });
        _notice('Exercise and protected answer key updated. Lesson returned to review.');
        _refresh();
      }
      prompt.dispose();
      explanation.dispose();
      for (final controller in options) {
        controller.dispose();
      }
    } on PostgrestException catch (error) {
      _notice('Could not edit exercise: ${error.message}');
    }
  }

  Future<void> _deleteExercise(Map<String, dynamic> exercise) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete exercise?'),
        content: const Text('The exercise and its protected answer key will be deleted. The lesson will return to draft and pending review.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await db.rpc('admin_delete_learning_exercise', params: {
        'p_exercise_id': exercise['id'],
      });
      _notice('Exercise deleted. Lesson returned to review.');
      _refresh();
    } on PostgrestException catch (error) {
      _notice('Could not delete exercise: ${error.message}');
    }
  }

  Widget _exerciseList(Map<String, dynamic> lesson) => FutureBuilder<List<Map<String, dynamic>>>(
    future: db.from('learning_exercises')
        .select('id,exercise_order,exercise_type,prompt,options,explanation,points')
        .eq('lesson_id', lesson['id'])
        .order('exercise_order'),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const LinearProgressIndicator();
      if (snapshot.hasError) return const Text('Could not load exercises.');
      final exercises = snapshot.data ?? const <Map<String, dynamic>>[];
      if (exercises.isEmpty) return const Padding(
        padding: EdgeInsets.only(left: 12, bottom: 8),
        child: Text('No exercises added yet.'),
      );
      return Column(children: [
        for (final exercise in exercises)
          ListTile(
            dense: true,
            contentPadding: const EdgeInsets.only(left: 12),
            title: Text(_exerciseTitle(exercise)),
            subtitle: Text(_exerciseSubtitle(exercise)),
            trailing: lesson['is_demo'] == true
                ? null
                : PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'edit') _editExercise(exercise);
                      if (value == 'edit_text') _saveTextExercise(lesson['id'].toString(), exercise: exercise);
                      if (value == 'delete') _deleteExercise(exercise);
                    },
                    itemBuilder: (_) => [
                      if (['fill_blank', 'short_answer'].contains(exercise['exercise_type']))
                        const PopupMenuItem(value: 'edit_text', child: Text('Edit text exercise')),
                      if (['multiple_choice', 'true_false'].contains(exercise['exercise_type']))
                        const PopupMenuItem(value: 'edit', child: Text('Edit exercise')),
                      const PopupMenuItem(value: 'delete', child: Text('Delete exercise')),
                    ],
                  ),
          ),
      ]);
    },
  );

  Future<void> _setReviewStatus(String table, Map<String, dynamic> row, String status) async {
    if (status == 'approved') {
      final approved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Approve learning content?'),
          content: const Text('Only approve after a knowledgeable Lukenye speaker has checked the wording, meaning, natural usage, exercise answers and any audio permissions.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Confirm review')),
          ],
        ),
      );
      if (approved != true) return;
    }
    try {
      await db.from(table).update({'review_status': status}).eq('id', row['id']);
      _notice(status == 'approved' ? 'Content marked as speaker-reviewed.' : 'Review status updated.');
      _refresh();
    } on PostgrestException catch (error) {
      _notice('Could not update review status: ${error.message}');
    }
  }

  Future<void> _setLessonStatus(Map<String, dynamic> lesson, Map<String, dynamic> course, String status) async {
    if (status == 'published') {
      if (!['approved', 'demo'].contains(lesson['review_status']) ||
          !['approved', 'demo'].contains(course['review_status'])) {
        _notice('Approve the course and lesson review before publishing.');
        return;
      }
      final exercises = await db.from('learning_exercises').select('id')
          .eq('lesson_id', lesson['id']);
      if (exercises.isEmpty) {
        _notice('Add at least one exercise before publishing.');
        return;
      }
      final ids = exercises.map((row) => row['id'] as String).toList();
      final keys = await db.from('learning_answer_keys').select('exercise_id').inFilter('exercise_id', ids);
      if (keys.length != ids.length) {
        _notice('Every exercise needs a protected answer key before publishing.');
        return;
      }
    }
    try {
      await db.from('learning_lessons').update({
        'status': status,
        'published_at': status == 'published' ? DateTime.now().toUtc().toIso8601String() : null,
      }).eq('id', lesson['id']);
      _notice('Lesson status changed to $status.');
      _refresh();
    } on PostgrestException catch (error) {
      _notice('Could not update lesson: ${error.message}');
    }
  }

  Future<void> _setCourseStatus(Map<String, dynamic> course, String status) async {
    if (status == 'published') {
      if (!['approved', 'demo'].contains(course['review_status'])) {
        _notice('Approve the course review before publishing.');
        return;
      }
      final lessons = await db.from('learning_lessons').select('id')
          .eq('course_id', course['id']).eq('status', 'published');
      if (lessons.isEmpty) {
        _notice('Publish at least one reviewed lesson first.');
        return;
      }
    }
    try {
      await db.from('learning_courses').update({
        'status': status,
        'published_at': status == 'published' ? DateTime.now().toUtc().toIso8601String() : null,
      }).eq('id', course['id']);
      _notice('Course status changed to $status.');
      _refresh();
    } on PostgrestException catch (error) {
      _notice('Could not update course: ${error.message}');
    }
  }

  Future<void> _showLessonHistory(Map<String, dynamic> lesson) async {
    try {
      final response = await db.rpc(
        'admin_get_lesson_revisions',
        params: {'p_lesson_id': lesson['id']},
      );
      final revisions = (response as List)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList(growable: false);
      if (!mounted) return;

      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Revision history · ${lesson['title']}'),
          content: SizedBox(
            width: 620,
            child: revisions.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'No saved revisions yet. Previous lesson content is '
                      'captured automatically when an editor makes a '
                      'substantive change.',
                    ),
                  )
                : ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 520),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: revisions.length,
                      separatorBuilder: (_, __) => const Divider(height: 24),
                      itemBuilder: (context, index) {
                        final revision = revisions[index];
                        final previous = Map<String, dynamic>.from(
                          revision['previous_row'] as Map,
                        );
                        final changedAt = DateTime.tryParse(
                          revision['changed_at']?.toString() ?? '',
                        )?.toLocal();
                        final content = (previous['content'] as List? ?? const [])
                            .whereType<Map>()
                            .map((block) => Map<String, dynamic>.from(block))
                            .toList(growable: false);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              changedAt == null
                                  ? 'Revision #${revision['revision_id']}'
                                  : 'Revision #${revision['revision_id']} · '
                                      '${MaterialLocalizations.of(context).formatMediumDate(changedAt)} '
                                      '${TimeOfDay.fromDateTime(changedAt).format(context)}',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              previous['title']?.toString() ?? 'Untitled lesson',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            if ((previous['summary'] ?? '').toString().isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(previous['summary'].toString()),
                              ),
                            const SizedBox(height: 6),
                            Text(
                              'Status: ${previous['status'] ?? 'unknown'} · '
                              'Review: ${previous['review_status'] ?? 'unknown'}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (content.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              const Text(
                                'Previous lesson content',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              for (final block in content)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    block['text']?.toString() ??
                                        block['term']?.toString() ??
                                        block.toString(),
                                  ),
                                ),
                            ],
                            const SizedBox(height: 6),
                            Text(
                              'Editor ID: ${revision['changed_by'] ?? 'Unavailable'}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        );
                      },
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } on PostgrestException catch (error) {
      _notice('Could not load revision history: ${error.message}');
    } catch (_) {
      _notice('Could not load revision history. Check your editor access.');
    }
  }

  Widget _reviewActions(String table, Map<String, dynamic> row) {
    final status = row['review_status']?.toString() ?? 'pending';
    if (status == 'demo') return const Chip(label: Text('Demo content'));
    return Wrap(spacing: 4, children: [
      if (status != 'in_review')
        TextButton(onPressed: () => _setReviewStatus(table, row, 'in_review'), child: const Text('Review')),
      if (status != 'approved')
        FilledButton.tonal(onPressed: () => _setReviewStatus(table, row, 'approved'), child: const Text('Approve')),
      if (status == 'approved')
        TextButton(onPressed: () => _setReviewStatus(table, row, 'pending'), child: const Text('Reopen review')),
    ]);
  }

  Widget _lessonList(Map<String, dynamic> course) => FutureBuilder<List<Map<String, dynamic>>>(
    future: db.from('learning_lessons')
        .select('id,slug,title,summary,lesson_order,estimated_minutes,xp_reward,content,status,review_status,is_demo')
        .eq('course_id', course['id']).eq('is_demo', false).order('lesson_order'),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const LinearProgressIndicator();
      if (snapshot.hasError) return const Text('Could not load lessons for this course.');
      final lessons = snapshot.data ?? const <Map<String, dynamic>>[];
      return Column(children: [
        for (final lesson in lessons)
          Card(
            margin: const EdgeInsets.symmetric(vertical: 5),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(lesson['title']?.toString() ?? ''),
                  subtitle: Text(_lessonSubtitle(lesson)),
                  trailing: lesson['is_demo'] == true
                      ? const Chip(label: Text('Demo · read-only'))
                      : PopupMenuButton<String>(
                          onSelected: (value) {
                            if (value == 'edit') _editLesson(lesson);
                            if (value == 'exercise') _createExercise(lesson);
                            if (value == 'text_exercise') _saveTextExercise(lesson['id'].toString());
                            if (value == 'publish') _setLessonStatus(lesson, course, 'published');
                            if (value == 'draft') _setLessonStatus(lesson, course, 'draft');
                          },
                          itemBuilder: (_) => [
                            const PopupMenuItem(value: 'edit', child: Text('Edit lesson')),
                            const PopupMenuItem(value: 'exercise', child: Text('Add choice exercise')),
                            const PopupMenuItem(value: 'text_exercise', child: Text('Add text-answer exercise')),
                            PopupMenuItem(value: lesson['status'] == 'published' ? 'draft' : 'publish',
                              child: Text(lesson['status'] == 'published' ? 'Unpublish lesson' : 'Publish lesson')),
                          ],
                        ),
                ),
                _reviewActions('learning_lessons', lesson),
                if (lesson['is_demo'] != true)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => _showLessonHistory(lesson),
                      icon: const Icon(Icons.history_rounded),
                      label: const Text('Revision history'),
                    ),
                  ),
                _exerciseList(lesson),
              ]),
            ),
          ),
      ]);
    },
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Learning administration'),
      actions: [IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh))],
    ),
    body: FutureBuilder<_LearningAdminData>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return Center(child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text('Could not load learning administration: ${snapshot.error}'),
        ));
        final data = snapshot.data;
        if (data == null || !data.allowed) return const Center(child: Text('Learning editor access is restricted.'));
        return ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Course studio', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Text('Create and edit drafts, add exercises, review language content and publish approved lessons.'),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminVocabularyPage(),
              ),
            ),
            icon: const Icon(Icons.record_voice_over_rounded),
            label: const Text('Manage vocabulary & recordings'),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: _createCourse, icon: const Icon(Icons.add), label: const Text('Create course')),
          for (final course in data.courses)
            Card(
              child: ExpansionTile(
                title: Text(course['title']?.toString() ?? ''),
                subtitle: Text(_courseSubtitle(course)),
                childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                children: [
                  Align(alignment: Alignment.centerLeft, child: Text(course['description']?.toString() ?? '')),
                  Wrap(spacing: 6, children: [
                    if (course['is_demo'] != true) ...[
                      OutlinedButton.icon(onPressed: () => _editCourse(course), icon: const Icon(Icons.edit_outlined), label: const Text('Edit course')),
                      OutlinedButton.icon(onPressed: () => _createLesson(course), icon: const Icon(Icons.add), label: const Text('Add lesson')),
                    ] else
                      const Chip(label: Text('Demo seed · read-only')),
                    TextButton(onPressed: () => _setCourseStatus(course, course['status'] == 'published' ? 'draft' : 'published'),
                      child: Text(course['status'] == 'published' ? 'Unpublish course' : 'Publish course')),
                  ]),
                  _reviewActions('learning_courses', course),
                  _lessonList(course),
                ],
              ),
            ),
          if (data.courses.isEmpty) const Padding(
            padding: EdgeInsets.all(20),
            child: Text('No courses yet. Create the first course draft.'),
          ),
          const SizedBox(height: 12),
          const Text('Demo content remains labelled as demo. Never mark a lesson approved unless its Lukenye wording and answers have been checked by a knowledgeable speaker.'),
        ]);
      },
    ),
  );
}

class _LearningAdminData {
  const _LearningAdminData({required this.allowed, this.courses = const []});
  final bool allowed;
  final List<Map<String, dynamic>> courses;
}

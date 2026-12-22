import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage({super.key});
  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage> {
  late Future<List<Map<String, dynamic>>> _courses;
  SupabaseClient get db => Supabase.instance.client;
  @override
  void initState() { super.initState(); _refresh(); }
  void _refresh() {
    _courses = db.from('learning_courses')
      .select('id,title,description,level,status')
      .order('title');
  }
  String slug(String s) => s.trim().toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');
  void notice(String s) {
    if (mounted) ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(s)));
  }
  String? requiredValue(String? v) =>
      v == null || v.trim().isEmpty ? 'Required' : null;

  Future<void> createCourse() async {
    final title = TextEditingController();
    final desc = TextEditingController();
    var level = 'beginner';
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(context: context, builder: (ctx) =>
      StatefulBuilder(builder: (ctx, setDialog) => AlertDialog(
        title: const Text('New course draft'),
        content: Form(key: key, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(controller: title, decoration: const InputDecoration(labelText: 'Title'), validator: requiredValue),
          TextFormField(controller: desc, decoration: const InputDecoration(labelText: 'Description')),
          DropdownButtonFormField(value: level, decoration: const InputDecoration(labelText: 'Level'),
            items: const [
              DropdownMenuItem(value: 'beginner', child: Text('Beginner')),
              DropdownMenuItem(value: 'intermediate', child: Text('Intermediate')),
              DropdownMenuItem(value: 'advanced', child: Text('Advanced')),
            ], onChanged: (v) => setDialog(() => level = v ?? 'beginner')),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Create')),
        ],
      )));
    if (ok == true) {
      try {
        await db.from('learning_courses').insert({
          'slug': slug(title.text), 'title': title.text.trim(),
          'description': desc.text.trim(), 'level': level,
          'created_by': db.auth.currentUser?.id,
        });
        if (mounted) setState(_refresh);
        notice('Course draft created.');
      } on PostgrestException catch (e) { notice('Create failed: ' + e.message); }
    }
    title.dispose(); desc.dispose();
  }

  Future<void> createLesson(Map<String, dynamic> course) async {
    final title = TextEditingController();
    final summary = TextEditingController();
    final body = TextEditingController();
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text('Lesson for ' + (course['title'] as String)),
      content: Form(key: key, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextFormField(controller: title, decoration: const InputDecoration(labelText: 'Title'), validator: requiredValue),
        TextFormField(controller: summary, decoration: const InputDecoration(labelText: 'Summary')),
        TextFormField(controller: body, decoration: const InputDecoration(labelText: 'Reading text'), maxLines: 4),
      ]))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Create draft')),
      ],
    ));
    if (ok == true) {
      try {
        final prior = await db.from('learning_lessons').select('lesson_order')
          .eq('course_id', course['id']).order('lesson_order', ascending: false).limit(1);
        final order = prior.isEmpty ? 1 : (prior.first['lesson_order'] as int) + 1;
        final text = body.text.trim();
        await db.from('learning_lessons').insert({
          'course_id': course['id'], 'slug': slug(title.text),
          'title': title.text.trim(), 'summary': summary.text.trim(),
          'lesson_order': order, 'estimated_minutes': 5, 'xp_reward': 10,
          'content': text.isEmpty ? [] : [{'type': 'paragraph', 'text': text}],
          'created_by': db.auth.currentUser?.id,
        });
        if (mounted) setState(_refresh);
        notice('Lesson draft created.');
      } on PostgrestException catch (e) { notice('Create failed: ' + e.message); }
    }
    title.dispose(); summary.dispose(); body.dispose();
  }

  Future<void> createExercise(Map<String, dynamic> lesson) async {
    final prompt = TextEditingController();
    final opts = List.generate(4, (_) => TextEditingController());
    final explanation = TextEditingController();
    var answer = 'a';
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(context: context, builder: (ctx) =>
      StatefulBuilder(builder: (ctx, setDialog) => AlertDialog(
        title: Text('Exercise · ' + (lesson['title'] as String)),
        content: Form(key: key, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(controller: prompt, decoration: const InputDecoration(labelText: 'Question'), validator: requiredValue),
          for (var i = 0; i < 4; i++)
            TextFormField(controller: opts[i], decoration: InputDecoration(labelText: 'Option ' + String.fromCharCode(65 + i)), validator: requiredValue),
          DropdownButtonFormField(value: answer, decoration: const InputDecoration(labelText: 'Correct option'),
            items: const [
              DropdownMenuItem(value: 'a', child: Text('A')),
              DropdownMenuItem(value: 'b', child: Text('B')),
              DropdownMenuItem(value: 'c', child: Text('C')),
              DropdownMenuItem(value: 'd', child: Text('D')),
            ], onChanged: (v) => setDialog(() => answer = v ?? 'a')),
          TextFormField(controller: explanation, decoration: const InputDecoration(labelText: 'Explanation')),
          const Text('Publish only after a knowledgeable Lukenye speaker verifies the question and answer.', style: TextStyle(fontSize: 12)),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Save exercise')),
        ],
      )));
    if (ok == true) {
      try {
        final prior = await db.from('learning_exercises').select('exercise_order')
          .eq('lesson_id', lesson['id']).order('exercise_order', ascending: false).limit(1);
        final order = prior.isEmpty ? 1 : (prior.first['exercise_order'] as int) + 1;
        final row = await db.from('learning_exercises').insert({
          'lesson_id': lesson['id'], 'exercise_order': order,
          'exercise_type': 'multiple_choice', 'prompt': prompt.text.trim(),
          'options': [
            for (var i = 0; i < 4; i++)
              {'id': String.fromCharCode(97 + i), 'label': opts[i].text.trim()},
          ],
          'explanation': explanation.text.trim(), 'points': 1,
        }).select('id').single();
        await db.from('learning_answer_keys').upsert({
          'exercise_id': row['id'], 'correct_answer': answer,
        }, onConflict: 'exercise_id');
        if (mounted) setState(_refresh);
        notice('Exercise and protected answer key saved.');
      } on PostgrestException catch (e) { notice('Save failed: ' + e.message); }
    }
    prompt.dispose(); explanation.dispose(); for (final c in opts) { c.dispose(); }
  }

  Future<void> setLessonStatus(Map<String, dynamic> lesson, String status) async {
    if (status == 'published') {
      final exercises = await db.from('learning_exercises')
        .select('id').eq('lesson_id', lesson['id']);
      final exerciseIds = exercises.map((row) => row['id'] as String).toList();
      if (exerciseIds.isEmpty) {
        notice('Add an exercise and answer key before publishing this lesson.'); return;
      }
      final keys = await db.from('learning_answer_keys')
        .select('exercise_id').inFilter('exercise_id', exerciseIds);
      if (keys.length != exerciseIds.length) {
        notice('Every exercise needs an answer key before publishing.'); return;
      }
    }
    try {
      await db.from('learning_lessons').update({
        'status': status,
        'published_at': status == 'published' ? DateTime.now().toUtc().toIso8601String() : null,
      }).eq('id', lesson['id']);
      if (mounted) setState(_refresh);
      notice('Lesson status changed to ' + status + '.');
    } on PostgrestException catch (e) { notice('Update failed: ' + e.message); }
  }

  Future<void> setCourseStatus(Map<String, dynamic> course, String status) async {
    if (status == 'published') {
      final lessons = await db.from('learning_lessons').select('id')
        .eq('course_id', course['id']).eq('status', 'published');
      if (lessons.isEmpty) { notice('Publish at least one lesson first.'); return; }
    }
    try {
      await db.from('learning_courses').update({
        'status': status,
        'published_at': status == 'published' ? DateTime.now().toUtc().toIso8601String() : null,
      }).eq('id', course['id']);
      if (mounted) setState(_refresh);
      notice('Course status changed to ' + status + '.');
    } on PostgrestException catch (e) { notice('Update failed: ' + e.message); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Learning administration'),
      actions: [IconButton(onPressed: () => setState(_refresh), icon: const Icon(Icons.refresh))]),
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: _courses,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snap.hasError) return Center(child: Text('Could not load courses: ' + snap.error.toString()));
        final courses = snap.data ?? const <Map<String, dynamic>>[];
        return ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Course studio', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF142B45))),
          const Text('Create drafts, add lessons and exercises, and publish reviewed material.'),
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: createCourse, icon: const Icon(Icons.add), label: const Text('Create course')),
          for (final course in courses) Card(child: ExpansionTile(
            title: Text(course['title'] as String),
            subtitle: Text((course['level'] as String) + ' · ' + (course['status'] as String)),
            childrenPadding: const EdgeInsets.all(12),
            children: [
              Align(alignment: Alignment.centerLeft, child: Text(course['description'] as String)),
              Wrap(spacing: 8, children: [
                OutlinedButton.icon(onPressed: () => createLesson(course), icon: const Icon(Icons.add), label: const Text('Add lesson')),
                TextButton(onPressed: () => setCourseStatus(course, course['status'] == 'published' ? 'draft' : 'published'),
                  child: Text(course['status'] == 'published' ? 'Unpublish' : 'Publish course')),
              ]),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: db.from('learning_lessons').select('id,title,status,xp_reward')
                  .eq('course_id', course['id']).order('lesson_order'),
                builder: (context, lessonSnap) {
                  if (lessonSnap.connectionState == ConnectionState.waiting) return const LinearProgressIndicator();
                  if (lessonSnap.hasError) return const Text('Unable to load lessons.');
                  final lessons = lessonSnap.data ?? const <Map<String, dynamic>>[];
                  return Column(children: [
                    for (final lesson in lessons) ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(lesson['title'] as String),
                      subtitle: Text((lesson['status'] as String) + ' · ' + (lesson['xp_reward'] as int).toString() + ' XP'),
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) {
                          if (v == 'exercise') createExercise(lesson);
                          if (v == 'publish') setLessonStatus(lesson, 'published');
                          if (v == 'draft') setLessonStatus(lesson, 'draft');
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(value: 'exercise', child: Text('Add exercise')),
                          PopupMenuItem(value: lesson['status'] == 'published' ? 'draft' : 'publish',
                            child: Text(lesson['status'] == 'published' ? 'Unpublish lesson' : 'Publish lesson')),
                        ],
                      ),
                    ),
                  ]);
                },
              ),
            ],
          )),
          if (courses.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Text('No courses yet. Create the first course draft.')),
        ]);
      },
    ),
  );
}

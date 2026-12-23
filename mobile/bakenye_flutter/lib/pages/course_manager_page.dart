import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CourseManagerPage extends StatefulWidget {
  const CourseManagerPage({super.key});
  @override
  State<CourseManagerPage> createState() => _CourseManagerPageState();
}

class _CourseManagerPageState extends State<CourseManagerPage> {
  final db = Supabase.instance.client;
  late Future<void> loading;
  bool allowed = false;
  List<Map<String, dynamic>> courses = [];

  @override
  void initState() {
    super.initState();
    loading = refresh();
  }

  Future<void> refresh() async {
    final user = db.auth.currentUser;
    if (user == null) return;
    final profile = await db.from('profiles').select('role,status')
        .eq('id', user.id).maybeSingle();
    if (profile == null || profile['status'] != 'active' ||
        !['admin', 'super_admin'].contains(profile['role'])) return;
    final rows = await db.from('learning_courses')
        .select('id,slug,title,description,level,status,sort_order')
        .order('sort_order').order('title');
    if (!mounted) return;
    setState(() {
      allowed = true;
      courses = rows.map((e) => Map<String, dynamic>.from(e)).toList();
    });
  }

  void reload() => setState(() => loading = refresh());

  String slugify(String value) => value.toLowerCase().trim()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');

  void message(String value) {
    if (mounted) ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> editCourse([Map<String, dynamic>? course]) async {
    final title = TextEditingController(text: course?['title']?.toString() ?? '');
    final slug = TextEditingController(text: course?['slug']?.toString() ?? '');
    final description = TextEditingController(text: course?['description']?.toString() ?? '');
    final order = TextEditingController(text: (course?['sort_order'] ?? courses.length + 1).toString());
    var level = course?['level']?.toString() ?? 'beginner';
    var status = course?['status']?.toString() ?? 'draft';
    final saved = await showDialog<bool>(context: context, builder: (ctx) =>
      StatefulBuilder(builder: (ctx, setDialog) => AlertDialog(
        title: Text(course == null ? 'Create course' : 'Edit course'),
        content: SizedBox(width: 480, child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: title, onChanged: (_) => setDialog(() {}),
              decoration: const InputDecoration(labelText: 'Title')),
            TextField(controller: slug, decoration: const InputDecoration(labelText: 'Slug (optional)')),
            TextField(controller: description, minLines: 2, maxLines: 4,
              decoration: const InputDecoration(labelText: 'Description')),
            DropdownButtonFormField<String>(value: level,
              decoration: const InputDecoration(labelText: 'Level'),
              items: const [
                DropdownMenuItem(value: 'beginner', child: Text('Beginner')),
                DropdownMenuItem(value: 'intermediate', child: Text('Intermediate')),
                DropdownMenuItem(value: 'advanced', child: Text('Advanced')),
              ], onChanged: (v) => setDialog(() => level = v ?? level)),
            DropdownButtonFormField<String>(value: status,
              decoration: const InputDecoration(labelText: 'Status'),
              items: const [
                DropdownMenuItem(value: 'draft', child: Text('Draft')),
                DropdownMenuItem(value: 'published', child: Text('Published')),
                DropdownMenuItem(value: 'archived', child: Text('Archived')),
              ], onChanged: (v) => setDialog(() => status = v ?? status)),
            TextField(controller: order, keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Display order')),
          ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: title.text.trim().length < 3 ? null : () => Navigator.pop(ctx, true),
            child: const Text('Save')),
        ],
      )));
    if (saved == true) {
      try {
        final user = db.auth.currentUser;
        if (user == null) throw StateError('Sign in required');
        if (status == 'published') {
          if (course == null) throw StateError('Create as draft, add a published lesson, then publish the course.');
          final rows = await db.from('learning_lessons').select('id')
            .eq('course_id', course['id']).eq('status', 'published').limit(1);
          if ((rows as List).isEmpty) throw StateError('Publish at least one lesson first.');
        }
        final data = <String, dynamic>{
          'slug': slug.text.trim().isEmpty ? slugify(title.text) : slug.text.trim(),
          'title': title.text.trim(), 'description': description.text.trim(),
          'level': level, 'status': status,
          'sort_order': int.tryParse(order.text) ?? 0,
          'review_status': status == 'published' ? 'approved' : 'pending',
          'published_at': status == 'published' ? DateTime.now().toUtc().toIso8601String() : null,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        };
        if (course == null) {
          data['created_by'] = user.id;
          await db.from('learning_courses').insert(data);
        } else {
          await db.from('learning_courses').update(data).eq('id', course['id']);
        }
        message('Course saved.');
        reload();
      } catch (e) {
        message(e.toString().contains('Publish at least one') ||
            e.toString().contains('Create as draft') ? e.toString() :
            'Could not save course. Check slug uniqueness and admin permissions.');
      }
    }
    title.dispose(); slug.dispose(); description.dispose(); order.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: loading, builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (snapshot.hasError) return Scaffold(appBar: AppBar(title: const Text('Course manager')),
        body: Center(child: TextButton(onPressed: reload, child: const Text('Retry'))));
      if (!allowed) return Scaffold(appBar: AppBar(title: const Text('Course manager')),
        body: const Center(child: Text('Active learning editor access is required.')));
      return Scaffold(
        appBar: AppBar(title: const Text('Course manager'), actions: [
          IconButton(onPressed: reload, icon: const Icon(Icons.refresh)),
          IconButton(onPressed: () => editCourse(), icon: const Icon(Icons.add)),
        ]),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Courses', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const Text('Drafts are hidden from learners. Add and publish lessons before publishing a course.'),
          const SizedBox(height: 12),
          if (courses.isEmpty) const Text('No courses yet.'),
          for (final course in courses)
            Card(child: ListTile(
              leading: const Icon(Icons.menu_book_rounded),
              title: Text(course['title'].toString()),
              subtitle: Text(course['level'].toString() + ' · ' + course['status'].toString()),
              trailing: PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'edit') editCourse(course);
                  if (v == 'lessons') Navigator.push(context, MaterialPageRoute<void>(
                    builder: (_) => _LessonsManager(course: course)));
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'lessons', child: Text('Manage lessons')),
                  PopupMenuItem(value: 'edit', child: Text('Edit course')),
                ]),
              onTap: () => Navigator.push(context, MaterialPageRoute<void>(
                builder: (_) => _LessonsManager(course: course))),
            )),
        ]),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => editCourse(), icon: const Icon(Icons.add),
          label: const Text('New course')),
      );
    });

}

class _LessonsManager extends StatefulWidget {
  const _LessonsManager({required this.course});
  final Map<String, dynamic> course;
  @override
  State<_LessonsManager> createState() => _LessonsManagerState();
}

class _LessonsManagerState extends State<_LessonsManager> {
  final db = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> lessons;
  @override
  void initState() { super.initState(); lessons = load(); }
  Future<List<Map<String, dynamic>>> load() async {
    final rows = await db.from('learning_lessons')
      .select('id,course_id,slug,title,summary,lesson_order,estimated_minutes,xp_reward,content,status')
      .eq('course_id', widget.course['id']).order('lesson_order');
    return rows.map((e) => Map<String, dynamic>.from(e)).toList();
  }
  void reload() => setState(() => lessons = load());
  String slugify(String s) => s.toLowerCase().trim()
    .replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');
  void message(String s) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s))); }

  Future<void> editLesson([Map<String, dynamic>? lesson]) async {
    final existing = await lessons;
    final title = TextEditingController(text: lesson?['title']?.toString() ?? '');
    final slug = TextEditingController(text: lesson?['slug']?.toString() ?? '');
    final summary = TextEditingController(text: lesson?['summary']?.toString() ?? '');
    final content = TextEditingController(text: const JsonEncoder.withIndent('  ').convert(lesson?['content'] ?? []));
    final order = TextEditingController(text: (lesson?['lesson_order'] ?? existing.length + 1).toString());
    final mins = TextEditingController(text: (lesson?['estimated_minutes'] ?? 5).toString());
    final xp = TextEditingController(text: (lesson?['xp_reward'] ?? 10).toString());
    var status = lesson?['status']?.toString() ?? 'draft';
    final saved = await showDialog<bool>(context: context, builder: (ctx) =>
      StatefulBuilder(builder: (ctx, setDialog) => AlertDialog(
        title: Text(lesson == null ? 'New lesson' : 'Edit lesson'),
        content: SizedBox(width: 560, child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: title, onChanged: (_) => setDialog(() {}), decoration: const InputDecoration(labelText: 'Title')),
            TextField(controller: slug, decoration: const InputDecoration(labelText: 'Slug (optional)')),
            TextField(controller: summary, minLines: 2, maxLines: 3, decoration: const InputDecoration(labelText: 'Summary')),
            TextField(controller: content, minLines: 8, maxLines: 14,
              decoration: const InputDecoration(labelText: 'Content blocks (JSON array)',
                helperText: 'Blocks support heading, paragraph, example, vocabulary, audio and video.')),
            TextField(controller: order, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Order')),
            TextField(controller: mins, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Minutes')),
            TextField(controller: xp, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'XP reward')),
            DropdownButtonFormField<String>(value: status, decoration: const InputDecoration(labelText: 'Status'),
              items: const [DropdownMenuItem(value: 'draft', child: Text('Draft')),
                DropdownMenuItem(value: 'published', child: Text('Published')),
                DropdownMenuItem(value: 'archived', child: Text('Archived'))],
              onChanged: (v) => setDialog(() => status = v ?? status)),
          ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: title.text.trim().length < 3 ? null : () => Navigator.pop(ctx, true), child: const Text('Save lesson')),
        ],
      )));
    if (saved == true) {
      try {
        final parsed = jsonDecode(content.text);
        if (parsed is! List) throw const FormatException();
        final user = db.auth.currentUser;
        if (user == null) throw StateError('Sign in required');
        final data = <String, dynamic>{
          'course_id': widget.course['id'], 'slug': slug.text.trim().isEmpty ? slugify(title.text) : slug.text.trim(),
          'title': title.text.trim(), 'summary': summary.text.trim(),
          'lesson_order': int.tryParse(order.text) ?? 1, 'estimated_minutes': int.tryParse(mins.text) ?? 5,
          'xp_reward': int.tryParse(xp.text) ?? 10, 'content': parsed, 'status': status,
          'review_status': status == 'published' ? 'approved' : 'pending',
          'published_at': status == 'published' ? DateTime.now().toUtc().toIso8601String() : null,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        };
        if (lesson == null) { data['created_by'] = user.id; await db.from('learning_lessons').insert(data); }
        else { await db.from('learning_lessons').update(data).eq('id', lesson['id']); }
        message('Lesson saved.'); reload();
      } catch (e) {
        message(e is FormatException ? 'Content must be valid JSON with an array at the top level.' : 'Could not save lesson. Check fields and permissions.');
      }
    }
    title.dispose(); slug.dispose(); summary.dispose(); content.dispose(); order.dispose(); mins.dispose(); xp.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.course['title'].toString()), actions: [
      IconButton(onPressed: reload, icon: const Icon(Icons.refresh)),
      IconButton(onPressed: () => editLesson(), icon: const Icon(Icons.add)),
    ]),
    body: FutureBuilder<List<Map<String, dynamic>>>(future: lessons, builder: (context, snap) {
      if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snap.hasError) return Center(child: TextButton(onPressed: reload, child: const Text('Retry')));
      final rows = snap.data ?? [];
      return ListView(padding: const EdgeInsets.all(16), children: [
        Text(rows.length.toString() + ' lessons', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        for (final lesson in rows)
          Card(child: ListTile(
            title: Text(lesson['title'].toString()),
            subtitle: Text(lesson['status'].toString() + ' · ' + lesson['estimated_minutes'].toString() + ' min · ' + lesson['xp_reward'].toString() + ' XP'),
            trailing: PopupMenuButton<String>(onSelected: (v) {
              if (v == 'edit') editLesson(lesson);
              if (v == 'exercises') Navigator.push(context, MaterialPageRoute<void>(builder: (_) => _ExerciseManager(lesson: lesson)));
            }, itemBuilder: (_) => const [
              PopupMenuItem(value: 'exercises', child: Text('Manage exercises')),
              PopupMenuItem(value: 'edit', child: Text('Edit lesson')),
            ]),
            onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => _ExerciseManager(lesson: lesson))),
          )),
      ]);
    }),
    floatingActionButton: FloatingActionButton.extended(onPressed: () => editLesson(),
      icon: const Icon(Icons.add), label: const Text('New lesson')),
  );
}

class _ExerciseManager extends StatefulWidget {
  const _ExerciseManager({required this.lesson});
  final Map<String, dynamic> lesson;
  @override
  State<_ExerciseManager> createState() => _ExerciseManagerState();
}

class _ExerciseManagerState extends State<_ExerciseManager> {
  final db = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> exercises;
  @override
  void initState() { super.initState(); exercises = load(); }
  Future<List<Map<String, dynamic>>> load() async {
    final rows = await db.from('learning_exercises')
      .select('id,lesson_id,exercise_order,exercise_type,prompt,options,explanation,points')
      .eq('lesson_id', widget.lesson['id']).order('exercise_order');
    return rows.map((e) => Map<String, dynamic>.from(e)).toList();
  }
  void reload() => setState(() => exercises = load());
  void message(String s) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s))); }

  Future<void> editExercise([Map<String, dynamic>? exercise]) async {
    String answer = '';
    if (exercise != null) {
      final key = await db.from('learning_answer_keys').select('correct_answer')
        .eq('exercise_id', exercise['id']).maybeSingle();
      answer = key?['correct_answer']?.toString() ?? '';
    }
    final prompt = TextEditingController(text: exercise?['prompt']?.toString() ?? '');
    final options = TextEditingController(text: const JsonEncoder.withIndent('  ').convert(exercise?['options'] ?? [
      {'id': 'a', 'label': 'Option A'}, {'id': 'b', 'label': 'Option B'}, {'id': 'c', 'label': 'Option C'}]));
    final correct = TextEditingController(text: answer);
    final explanation = TextEditingController(text: exercise?['explanation']?.toString() ?? '');
    final order = TextEditingController(text: (exercise?['exercise_order'] ?? 1).toString());
    final points = TextEditingController(text: (exercise?['points'] ?? 1).toString());
    final saved = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text(exercise == null ? 'New multiple-choice exercise' : 'Edit exercise'),
      content: SizedBox(width: 560, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: prompt, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Question')),
        TextField(controller: options, minLines: 5, maxLines: 10, decoration: const InputDecoration(labelText: 'Options (JSON array of id and label)')),
        TextField(controller: correct, decoration: const InputDecoration(labelText: 'Correct option ID (e.g. a)')),
        TextField(controller: explanation, minLines: 2, maxLines: 3, decoration: const InputDecoration(labelText: 'Explanation')),
        TextField(controller: order, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Order')),
        TextField(controller: points, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Points')),
      ]))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save exercise')),
      ],
    ));
    if (saved == true) {
      try {
        if (prompt.text.trim().isEmpty) throw StateError('Question is required.');
        final parsed = jsonDecode(options.text);
        if (parsed is! List || parsed.length < 2) throw const FormatException();
        final ids = <String>{};
        for (final option in parsed) {
          if (option is! Map || option['id'] == null || option['label'] == null) throw const FormatException();
          ids.add(option['id'].toString());
        }
        if (!ids.contains(correct.text.trim())) throw StateError('The correct answer must match an option ID.');
        final data = <String, dynamic>{
          'lesson_id': widget.lesson['id'], 'exercise_order': int.tryParse(order.text) ?? 1,
          'exercise_type': 'multiple_choice', 'prompt': prompt.text.trim(), 'options': parsed,
          'explanation': explanation.text.trim(), 'points': int.tryParse(points.text) ?? 1, 'is_demo': false,
        };
        final row = exercise == null
          ? await db.from('learning_exercises').insert(data).select('id').single()
          : await db.from('learning_exercises').update(data).eq('id', exercise['id']).select('id').single();
        await db.from('learning_answer_keys').upsert({
          'exercise_id': row['id'], 'correct_answer': correct.text.trim(),
        }, onConflict: 'exercise_id');
        message('Exercise and private answer key saved.'); reload();
      } catch (e) {
        message(e is FormatException ? 'Options must be valid JSON with id and label fields.' :
          e.toString().contains('correct answer') ? 'Correct answer must match an option ID.' :
          'Could not save exercise. Check admin permissions and required fields.');
      }
    }
    prompt.dispose(); options.dispose(); correct.dispose(); explanation.dispose(); order.dispose(); points.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Exercises · ' + widget.lesson['title'].toString()), actions: [
      IconButton(onPressed: reload, icon: const Icon(Icons.refresh)),
      IconButton(onPressed: () => editExercise(), icon: const Icon(Icons.add)),
    ]),
    body: FutureBuilder<List<Map<String, dynamic>>>(future: exercises, builder: (context, snap) {
      if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snap.hasError) return Center(child: TextButton(onPressed: reload, child: const Text('Retry')));
      final rows = snap.data ?? [];
      return ListView(padding: const EdgeInsets.all(16), children: [
        Text(rows.length.toString() + ' exercises', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        for (final row in rows)
          Card(child: ListTile(title: Text(row['prompt'].toString()),
            subtitle: Text(row['exercise_type'].toString() + ' · ' + row['points'].toString() + ' point(s)'),
            trailing: const Icon(Icons.edit_outlined), onTap: () => editExercise(row))),
      ]);
    }),
    floatingActionButton: FloatingActionButton.extended(onPressed: () => editExercise(),
      icon: const Icon(Icons.add), label: const Text('New exercise')),
  );
}

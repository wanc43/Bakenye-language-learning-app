import 'package:flutter/material.dart';

import '../services/demo_content.dart';

class DemoLearningPage extends StatelessWidget {
  const DemoLearningPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Demo learning catalogue')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const _DemoNotice(),
            const SizedBox(height: 16),
            Text('Sample courses',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.onSurface)),
            const SizedBox(height: 8),
            for (final course in demoCourses)
              Card(
                elevation: 0,
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.menu_book_outlined)),
                  title: Text(course.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${course.description}\n${course.lessons.length} sample lessons · ${course.level}'),
                  isThreeLine: true,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => DemoCoursePage(course: course),
                  )),
                ),
              ),
            const SizedBox(height: 12),
            Text('Demo lessons run locally. They do not create learner records, award XP, or change the published Supabase catalogue.',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.5)),
          ],
        ),
      );
}

class DemoCoursePage extends StatelessWidget {
  const DemoCoursePage({super.key, required this.course});
  final DemoCourse course;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(course.title)),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const _DemoNotice(),
            const SizedBox(height: 16),
            Text(course.description, style: const TextStyle(fontSize: 16, height: 1.5)),
            const SizedBox(height: 16),
            for (var i = 0; i < course.lessons.length; i++)
              Card(
                elevation: 0,
                child: ListTile(
                  leading: CircleAvatar(child: Text('${i + 1}')),
                  title: Text(course.lessons[i].title),
                  subtitle: Text('${course.lessons[i].duration} min · Sample lesson'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => DemoLessonPage(lesson: course.lessons[i]),
                  )),
                ),
              ),
          ],
        ),
      );
}

class DemoLessonPage extends StatefulWidget {
  const DemoLessonPage({super.key, required this.lesson});
  final DemoLesson lesson;

  @override
  State<DemoLessonPage> createState() => _DemoLessonPageState();
}

class _DemoLessonPageState extends State<DemoLessonPage> {
  int? selected;
  bool checked = false;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Sample lesson')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const _DemoNotice(),
            const SizedBox(height: 16),
            Text(widget.lesson.title,
                style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.onSurface)),
            const SizedBox(height: 8),
            Text('${widget.lesson.duration} minutes · Demo only',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 16),
            Text(widget.lesson.summary, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            for (final paragraph in widget.lesson.paragraphs)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(paragraph, style: const TextStyle(fontSize: 16, height: 1.6)),
              ),
            const SizedBox(height: 12),
            const Text('Knowledge check', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(widget.lesson.question, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            for (var i = 0; i < widget.lesson.options.length; i++)
              Card(
                elevation: 0,
                child: RadioListTile<int>(
                  value: i,
                  groupValue: selected,
                  onChanged: checked ? null : (value) => setState(() => selected = value),
                  title: Text(widget.lesson.options[i]),
                ),
              ),
            if (checked)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  selected == widget.lesson.correctOption
                      ? 'Correct. ${widget.lesson.explanation}'
                      : 'Not quite. ${widget.lesson.explanation}',
                  style: const TextStyle(height: 1.5, fontWeight: FontWeight.w500),
                ),
              ),
            FilledButton(
              onPressed: selected == null || checked ? null : () => setState(() => checked = true),
              child: Text(checked ? 'Answer checked' : 'Check answer'),
            ),
          ],
        ),
      );
}

class _DemoNotice extends StatelessWidget {
  const _DemoNotice();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.secondaryContainer,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.science_outlined, color: Theme.of(context).colorScheme.onSecondaryContainer),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'DEMO CONTENT · These English examples demonstrate the app experience only. They are not published Lukenye lessons or authentic cultural records.',
                style: TextStyle(color: Theme.of(context).colorScheme.onSecondaryContainer, height: 1.45),
              ),
            ),
          ],
        ),
      );
}

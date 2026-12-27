import 'package:flutter/material.dart';

/// Local examples only. Never submitted to the live feed or represented as verified.
class DemoPreview extends StatelessWidget {
  const DemoPreview({super.key, required this.section});
  final String section;

  static const examples = <String, List<(String, String)>>{
    'Explore': [
      ('Collecting oral histories', 'Ask permission before recording a story. Record the speaker, date, place and any restrictions on sharing. This is a guide, not a historical account.'),
      ('Caring for cultural records', 'A useful archive entry includes a source, a description and the contributor’s permission. Keep private material private.'),
      ('Language documentation', 'Invite knowledgeable Lukenye speakers to review words, meanings and pronunciation before publication.'),
    ],
    'Community': [
      ('Discussion: learning Lukenye', 'What helps you practise a language regularly? Share a study tip without posting personal information.'),
      ('Discussion: cultural memories', 'What questions would you like to ask about documenting community history? Please ask permission before sharing someone else’s story.'),
      ('Discussion: diaspora connections', 'How can learners living away from home stay connected with language and culture?'),
    ],
    'News': [
      ('Sample learning update', 'This example shows how a learning release announcement will appear. It is not an official announcement.'),
      ('Sample archive update', 'This example shows how an archive notice will appear after editorial approval.'),
      ('Sample community notice', 'This is a preview of a future community notice, not a scheduled event.'),
    ],
    'Music': [
      ('Traditional song recording slot', 'Demo catalogue entry. Add a real recording only after the performer or rights holder has granted permission. The title, lyrics, language and cultural context must be confirmed by a knowledgeable Bakenye speaker.'),
      ('Call-and-response performance slot', 'Demo catalogue entry for a future performance recording. No audio is attached, and this is not the name of an existing song.'),
      ('Music and memory interview slot', 'Demo catalogue entry for an interview about music traditions. Record only with informed consent and preserve the contributor’s preferred attribution and sharing restrictions.'),
    ],
  };

  @override
  Widget build(BuildContext context) {
    final items = examples[section] ?? const <(String, String)>[];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 16),
      Text('$section demo preview', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
      const Text('Illustrative examples only — not published content.'),
      for (final item in items)
        Card(child: ListTile(
          leading: const Icon(Icons.preview_outlined),
          title: Text(item.$1),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showDialog<void>(context: context, builder: (context) => AlertDialog(
            title: Text(item.$1),
            content: SingleChildScrollView(child: Text(item.$2)),
            actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close'))],
          )),
        )),
    ]);
  }
}

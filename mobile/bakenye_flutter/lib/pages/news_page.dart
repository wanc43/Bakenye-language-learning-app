import 'demo_preview.dart';
import 'package:flutter/material.dart';
import '../widgets/voice_note_widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/published_admin_media_section.dart';

class NewsPage extends StatefulWidget {
  const NewsPage({super.key, required this.supabaseConfigured});
  final bool supabaseConfigured;
  @override
  State<NewsPage> createState() => _NewsPageState();
}

class _NewsPageState extends State<NewsPage> {
  late Future<List<Map<String,dynamic>>> _news;
  @override
  void initState() { super.initState(); _news = _load(); }

  @override
  void didUpdateWidget(covariant NewsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.supabaseConfigured && widget.supabaseConfigured) {
      setState(() => _news = _load());
    }
  }

  Future<List<Map<String,dynamic>>> _load() async {
    if (!widget.supabaseConfigured) return [];
    final rows = await Supabase.instance.client.from('app_news')
      .select('id,title,summary,body,category,published_at,audio_path,audio_duration_ms')
      .eq('is_published', true).order('published_at', ascending: false).limit(30);
    return rows.map((r) => Map<String,dynamic>.from(r)).toList();
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.fromLTRB(20,16,20,28), children: [
    const Text('Bakenye News', style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold)),
    const SizedBox(height: 6),
    Text('Verified updates from the Bakenye app team and approved cultural partners.',
      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
    const SizedBox(height: 14),
      const DemoPreview(section: 'News'),
      const PublishedAdminMediaSection(area: 'news'),
    FutureBuilder<List<Map<String,dynamic>>>(future: _news, builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()));
      if (snapshot.hasError) return Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('News is temporarily unavailable.'),
        TextButton(onPressed: () => setState(() => _news = _load()), child: const Text('Retry')),
      ])));
      final items = snapshot.data ?? [];
      if (items.isEmpty) return const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('No news has been published yet. Official updates, learning releases, cultural partnerships and community notices will appear here after editorial approval.', style: TextStyle(height: 1.5))));
      return Column(children: items.map((item) => Card(child: ListTile(
        contentPadding: const EdgeInsets.all(16), leading: const Icon(Icons.newspaper_rounded),
        title: Text(item['title']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Padding(padding: const EdgeInsets.only(top: 6), child: Text(item['summary']?.toString() ?? '')),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => NewsArticlePage(article: item))),
      ))).toList());
    }),
  ]);
}

class NewsArticlePage extends StatelessWidget {
  const NewsArticlePage({super.key, required this.article});
  final Map<String,dynamic> article;
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('News')),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      Text((article['category'] ?? 'update').toString().toUpperCase(), style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold, letterSpacing: 1)),
      const SizedBox(height: 12),
      Text(article['title']?.toString() ?? '', style: const TextStyle(fontSize: 25, fontWeight: FontWeight.bold)),
      const SizedBox(height: 12),
      Text(article['summary']?.toString() ?? '', style: const TextStyle(fontSize: 16, height: 1.5)),
      const Divider(height: 30),
      Text(article['body']?.toString() ?? '', style: const TextStyle(fontSize: 16, height: 1.7)),
      if (article['audio_path'] != null) ...[
        const SizedBox(height: 12),
        const Text('Audio update', style: TextStyle(fontWeight: FontWeight.bold)),
        VoiceNotePlayer(storagePath: article['audio_path'].toString(), durationMs: (article['audio_duration_ms'] as num?)?.toInt() ?? 0),
      ],
      const SizedBox(height: 16),
      PublishedAdminMediaSection(
        area: 'news',
        targetRecordId: article['id'].toString(),
      ),
    ]));
}

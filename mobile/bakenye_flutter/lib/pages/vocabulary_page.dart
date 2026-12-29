import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class VocabularyPage extends StatefulWidget {
  const VocabularyPage({super.key, required this.supabaseConfigured, this.initialEntryId});
  final bool supabaseConfigured;
  final String? initialEntryId;
  @override
  State<VocabularyPage> createState() => _VocabularyPageState();
}

class _VocabularyPageState extends State<VocabularyPage> {
  late Future<List<Map<String,dynamic>>> _entries;
  AudioPlayer? _player;
  StreamSubscription<void>? _completionSubscription;
  String? _playingId;
  @override
  void initState() {
    super.initState();
    _entries = _load();
  }
  Future<List<Map<String,dynamic>>> _load() async {
    if (!widget.supabaseConfigured) return [];
    var query = Supabase.instance.client.from('learning_pronunciation_entries')
      .select('id,lukenye_text,english_gloss,pronunciation_guide,sample_sentence,audio_url,speaker_name,dialect_note,storage_path')
      .eq('review_status','approved').eq('is_demo',false).not('lukenye_text','is',null);
    if (widget.initialEntryId != null && widget.initialEntryId!.isNotEmpty) {
      query = query.eq('id', widget.initialEntryId!);
    }
    final rows = await query.order('sort_order');
    return rows.map((r) => Map<String,dynamic>.from(r)).toList();
  }
  Future<void> _play(Map<String,dynamic> entry) async {
    var url = entry['audio_url']?.toString() ?? '';
    try {
      final path = entry['storage_path']?.toString();
      if (path != null && path.isNotEmpty) {
        url = await Supabase.instance.client.storage.from('learning-audio').createSignedUrl(path, 300);
      }
      if (!url.startsWith('https://')) return;
      final player = _player ??= AudioPlayer();
      _completionSubscription ??= player.onPlayerComplete.listen((_) {
        if (mounted) setState(() => _playingId = null);
      });
      await player.stop();
      await player.play(UrlSource(url));
      if (mounted) setState(() => _playingId = entry['id'].toString());
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Audio could not be played. Try again later.')));
    }
  }
  @override
  void dispose() {
    _completionSubscription?.cancel();
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Vocabulary & phrases')),
    body: FutureBuilder<List<Map<String,dynamic>>>(future: _entries, builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Verified vocabulary is temporarily unavailable.'),
        TextButton(onPressed: () => setState(() => _entries = _load()), child: const Text('Retry')),
      ]));
      final rows = snapshot.data ?? [];
      if (rows.isEmpty) return ListView(padding: const EdgeInsets.all(20), children: const [
        Card(child: Padding(padding: EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Native-speaker recordings are being prepared.', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          SizedBox(height: 8),
          Text('Vocabulary and phrases will appear here only after a fluent Lukenye speaker supplies the wording, meaning and pronunciation, and an editor approves the entry. No generated voice or invented translation will be presented as authentic.', style: TextStyle(height: 1.55)),
        ]))),
      ]);
      return ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Reviewed words and phrases', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        for (final row in rows) Card(child: ListTile(
          title: Text(row['lukenye_text']?.toString() ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          subtitle: Padding(padding: const EdgeInsets.only(top: 5), child: Text([
            row['english_gloss']?.toString() ?? '',
            row['pronunciation_guide']?.toString() ?? '',
            row['sample_sentence']?.toString() ?? '',
            if ((row['speaker_name'] ?? '').toString().isNotEmpty) 'Speaker: ' + row['speaker_name'].toString(),
            row['dialect_note']?.toString() ?? '',
          ].where((v) => v.isNotEmpty).join('\n'))),
          trailing: row['audio_url'] == null && row['storage_path'] == null ? const Icon(Icons.mic_off_outlined) : IconButton(
            tooltip: 'Play native-speaker audio',
            onPressed: () => _play(row),
            icon: Icon(_playingId == row['id'].toString() ? Icons.graphic_eq_rounded : Icons.play_circle_fill_rounded),
          ),
        )),
      ]);
    }));
}

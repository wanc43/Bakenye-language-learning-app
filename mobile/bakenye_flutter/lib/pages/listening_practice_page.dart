import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Formative practice only; scored lesson attempts remain server-authoritative.
class ListeningPracticePage extends StatefulWidget {
  const ListeningPracticePage({super.key});
  @override
  State<ListeningPracticePage> createState() => _ListeningPracticePageState();
}

class _ListeningPracticePageState extends State<ListeningPracticePage> {
  final _player = AudioPlayer();
  late final StreamSubscription<void> _completionSubscription;
  late Future<List<Map<String, dynamic>>> _entries;
  int _index = 0;
  String? _answer;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _entries = _load();
    _completionSubscription = _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final rows = await Supabase.instance.client
        .from('learning_pronunciation_entries')
        .select('id,english_gloss,audio_url,storage_path')
        .eq('review_status', 'approved')
        .eq('is_demo', false)
        .not('lukenye_text', 'is', null)
        .order('sort_order');

    final seen = <String>{};
    return rows.map((r) => Map<String, dynamic>.from(r)).where((entry) {
      final gloss = (entry['english_gloss'] as String? ?? '').trim();
      final directUrl = (entry['audio_url'] as String? ?? '').trim();
      final storagePath = (entry['storage_path'] as String? ?? '').trim();
      final hasPrivateStoragePath = storagePath.isNotEmpty;
      final hasDirectHttpsUrl = directUrl.startsWith('https://');
      return gloss.isNotEmpty &&
          (hasPrivateStoragePath || hasDirectHttpsUrl) &&
          seen.add(gloss.toLowerCase());
    }).toList(growable: false);
  }

  Future<void> _play(Map<String, dynamic> entry) async {
    if (_playing) return;
    setState(() => _playing = true);

    try {
      final path = (entry['storage_path'] as String? ?? '').trim();
      final directUrl = (entry['audio_url'] as String? ?? '').trim();
      // Private Storage paths take precedence. Never expose a service key;
      // the signed URL is generated with the current user's session.
      final url = path.isNotEmpty
          ? await Supabase.instance.client.storage
              .from('learning-audio')
              .createSignedUrl(path, 300)
          : directUrl;

      if (!url.startsWith('https://')) {
        throw StateError('No valid HTTPS audio source is configured.');
      }
      if (!mounted) return;
      await _player.stop();
      await _player.play(UrlSource(url));
    } catch (_) {
      if (!mounted) return;
      setState(() => _playing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Audio unavailable. Please try again.')),
      );
    }
  }

  @override
  void dispose() {
    _completionSubscription.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _next(int count) async {
    await _player.stop();
    if (!mounted) return;
    setState(() {
      _index = (_index + 1) % count;
      _answer = null;
      _playing = false;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Listening practice')),
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: _entries,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Recordings could not be loaded.'),
            TextButton(onPressed: () => setState(() {
              _index = 0;
              _answer = null;
              _entries = _load();
            }), child: const Text('Retry')),
          ]));
        }
        final entries = snapshot.data ?? [];
        if (entries.length < 2) {
          return const Center(child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Listening practice needs at least two approved recordings with different meanings.'),
          ));
        }
        final entry = entries[_index];
        final correct = entry['english_gloss'] as String;
        final choices = <String>[
          for (var i = 0; i < entries.length && i < 4; i++)
            entries[(_index + i) % entries.length]['english_gloss'] as String,
        ];
        final shift = (_index + 1) % choices.length;
        final ordered = [...choices.skip(shift), ...choices.take(shift)];
        return ListView(padding: const EdgeInsets.all(20), children: [
          Text('Question ${_index + 1} of ${entries.length}'),
          const SizedBox(height: 12),
          const Text('Listen and choose the English meaning.',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _playing ? null : () => _play(entry),
            icon: const Icon(Icons.volume_up),
            label: Text(_playing ? 'Playing…' : 'Play / replay recording'),
          ),
          const SizedBox(height: 16),
          for (final choice in ordered)
            Card(child: RadioListTile<String>(
              value: choice, groupValue: _answer,
              onChanged: _answer != null ? null : (value) {
                if (value != null) setState(() => _answer = value);
              },
              title: Text(choice),
            )),
          if (_answer != null) ...[
            const SizedBox(height: 12),
            Text(_answer == correct ? 'Correct!' : 'Correct meaning: $correct'),
            FilledButton(onPressed: () => _next(entries.length),
                child: Text(_index + 1 == entries.length ? 'Practice again' : 'Next question')),
          ],
          const SizedBox(height: 16),
          const Text('Practice only. Scored lesson exercises award XP after a first passing submission.'),
        ]);
      },
    ),
  );
}

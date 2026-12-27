import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'demo_preview.dart';

class LukenyeMusicPage extends StatefulWidget {
  const LukenyeMusicPage({
    super.key,
    required this.supabaseConfigured,
  });

  final bool supabaseConfigured;

  @override
  State<LukenyeMusicPage> createState() => _LukenyeMusicPageState();
}

class _LukenyeMusicPageState extends State<LukenyeMusicPage> {
  final AudioPlayer _player = AudioPlayer();
  late Future<List<Map<String, dynamic>>> _tracks;
  String? _playingId;
  PlayerState _playerState = PlayerState.stopped;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tracks = widget.supabaseConfigured
        ? _loadTracks()
        : Future.value(const <Map<String, dynamic>>[]);
    _player.onPlayerStateChanged.listen((state) {
      if (mounted) setState(() => _playerState = state);
    });
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() {
        _playingId = null;
        _playerState = PlayerState.completed;
      });
    });
  }

  @override
  void didUpdateWidget(covariant LukenyeMusicPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.supabaseConfigured && widget.supabaseConfigured) {
      setState(() => _tracks = _loadTracks());
    }
  }

  Future<List<Map<String, dynamic>>> _loadTracks() async {
    final client = Supabase.instance.client;
    // These independent catalogue requests run concurrently.
    final results = await Future.wait([
      client
          .from('lukenye_music_tracks')
          .select('id, title, artist, album, cover_image_url, audio_storage_path, cover_storage_path, cultural_context, audio_url, duration_seconds')
          .eq('is_published', true)
          .order('created_at', ascending: false),
      client
          .from('learning_media_assets')
          .select('id, title, description, media_url, duration_seconds')
          .eq('collection_key', 'music')
          .eq('is_published', true)
          .eq('is_demo', true),
    ]);
    final rows = results[0];
    final placeholders = results[1];
    final tracks = rows.map((row) => Map<String, dynamic>.from(row)).toList();
    for (final track in tracks) {
      final audioPath = track['audio_storage_path']?.toString();
      if (audioPath != null && audioPath.isNotEmpty) {
        track['audio_url'] = await client.storage.from('lukenye-music').createSignedUrl(audioPath, 3600);
      }
      final coverPath = track['cover_storage_path']?.toString();
      if (coverPath != null && coverPath.isNotEmpty) {
        track['cover_image_url'] = await client.storage.from('lukenye-music').createSignedUrl(coverPath, 3600);
      }
    }
    for (final row in placeholders) {
      tracks.add({
        'id': row['id'],
        'title': row['title'],
        'artist': 'Demo placeholder',
        'album': '',
        'cover_image_url': null,
        'cultural_context': row['description'],
        'audio_url': row['media_url'],
        'duration_seconds': row['duration_seconds'],
        'is_placeholder': true,
      });
    }
    return tracks;
  }
  Future<void> _toggleTrack(Map<String, dynamic> track) async {
    final id = track['id'] as String;
    if (_playingId == id && _playerState == PlayerState.playing) {
      await _player.pause();
      return;
    }
    if (_playingId == id && _playerState == PlayerState.paused) {
      await _player.resume();
      return;
    }
    final url = track['audio_url'] as String?;
    if (url == null || !url.startsWith('https://')) {
      setState(() => _error = 'This is a catalogue placeholder. Add a permission-cleared recording before playback.');
      return;
    }
    try {
      setState(() {
        _error = null;
        _playingId = id;
      });
      await _player.stop();
      await _player.play(UrlSource(url));
    } catch (_) {
      if (mounted) setState(() {
        _playingId = null;
        _error = 'The recording could not be played. Check your connection and try again.';
      });
    }
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(
        future: _tracks,
        builder: (context, snapshot) {
          final tracks = snapshot.data ?? const <Map<String, dynamic>>[];
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: const Color(0xFF142B45),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('SOUNDS OF OUR HERITAGE',
                        style: TextStyle(
                            color: Color(0xFFD6A84F),
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.3)),
                    SizedBox(height: 12),
                    Text('Lukenye music & song',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 25,
                            fontWeight: FontWeight.bold)),
                    SizedBox(height: 8),
                    Text(
                      'Listen to recordings shared with permission, and learn the stories and context behind them.',
                      style: TextStyle(color: Colors.white70, height: 1.5),
                    ),
                  ],
                ),
              ),
              const DemoPreview(section: 'Music'),
              const SizedBox(height: 22),
              Text('Music collection',
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontSize: 20,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (snapshot.connectionState == ConnectionState.waiting)
                const Center(
                    child: Padding(
                        padding: EdgeInsets.all(24),
                        child: CircularProgressIndicator()))
              else if (snapshot.hasError)
                _MusicMessage(
                  icon: Icons.cloud_off_outlined,
                  message: 'The music collection is not available yet. Please try again later.',
                  action: TextButton(
                    onPressed: () => setState(() => _tracks = _loadTracks()),
                    child: const Text('Retry'),
                  ),
                )
              else if (tracks.isEmpty)
                const _MusicMessage(
                  icon: Icons.library_music_outlined,
                  message: 'No recordings have been published yet. Approved Lukenye songs will appear here when the cultural team uploads recordings and confirms permission to share them.',
                )
              else
                for (final track in tracks)
                  Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      leading: _MusicCover(url: track['cover_image_url']?.toString()),
                      title: Text(track['title'] as String,
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text([
                        if ((track['artist'] as String?)?.isNotEmpty ?? false)
                          track['artist'] as String,
                        if ((track['album'] as String?)?.isNotEmpty ?? false)
                          track['album'] as String,
                        if ((track['cultural_context'] as String?)?.isNotEmpty ?? false)
                          track['cultural_context'] as String,
                      ].join('\n')),
                      isThreeLine:
                          (track['cultural_context'] as String?)?.isNotEmpty ?? false,
                      trailing: (track['audio_url'] as String?)?.startsWith('https://') == true
                          ? IconButton(
                              tooltip: _playingId == track['id'] &&
                                      _playerState == PlayerState.playing
                                  ? 'Pause'
                                  : 'Play',
                              icon: Icon(
                                _playingId == track['id'] &&
                                        _playerState == PlayerState.playing
                                    ? Icons.pause_circle_filled_rounded
                                    : Icons.play_circle_fill_rounded,
                                size: 34,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              onPressed: () => _toggleTrack(track),
                            )
                          : const Tooltip(
                              message: 'Recording pending approval and upload',
                              child: Icon(Icons.music_off_rounded, color: Color(0xFF98A2B3)),
                            ),
                    ),
                  ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!,
                      style: const TextStyle(color: Colors.redAccent)),
                ),
              const SizedBox(height: 16),
              const _MusicMessage(
                icon: Icons.verified_user_outlined,
                message: 'Recordings are published only with permission from the performers or rights holders. Song names, translations and cultural explanations must be reviewed by knowledgeable Bakenye speakers.',
              ),
            ],
          );
        },
      );
}

class _MusicMessage extends StatelessWidget {
  const _MusicMessage({
    required this.icon,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        color: Theme.of(context).colorScheme.secondaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.onSecondaryContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(message,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.onSecondaryContainer, height: 1.5)),
                    if (action != null) action!,
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}


class _MusicCover extends StatelessWidget {
  const _MusicCover({required this.url});
  final String? url;

  @override
  Widget build(BuildContext context) {
    final value = url?.trim() ?? '';
    if (value.startsWith('https://')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(
          value,
          width: 54,
          height: 54,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _fallback(context),
        ),
      );
    }
    return _fallback(context);
  }

  Widget _fallback(BuildContext context) => CircleAvatar(
    backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
    child: Icon(Icons.music_note_rounded, color: Theme.of(context).colorScheme.primary),
  );
}

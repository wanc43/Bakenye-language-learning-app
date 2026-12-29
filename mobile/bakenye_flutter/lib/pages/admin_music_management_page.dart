import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminMusicManagementPage extends StatefulWidget {
  const AdminMusicManagementPage({super.key});
  @override
  State<AdminMusicManagementPage> createState() => _AdminMusicManagementPageState();
}

class _AdminMusicManagementPageState extends State<AdminMusicManagementPage> {
  final SupabaseClient _db = Supabase.instance.client;
  final AudioPlayer _player = AudioPlayer();
  late Future<bool> _access = _checkAccess();
  late Future<List<Map<String, dynamic>>> _tracks = _load();
  String _filter = 'all';
  String? _playingId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingId = null);
    });
  }

  @override
  void dispose() { _player.dispose(); super.dispose(); }

  Future<bool> _checkAccess() async {
    final user = _db.auth.currentUser;
    if (user == null) return false;
    final profile = await _db.from('profiles').select('role,status')
        .eq('id', user.id).maybeSingle();
    return profile != null &&
        ['admin', 'super_admin'].contains(profile['role']) &&
        profile['status'] == 'active';
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final rows = await _db.from('lukenye_music_tracks')
        .select('id,title,artist,album,cultural_context,audio_url,audio_storage_path,'
            'cover_storage_path,duration_seconds,permission_confirmed,is_published,created_at')
        .order('created_at', ascending: false).limit(200);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  void _refresh() => setState(() { _access = _checkAccess(); _tracks = _load(); });

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  String _mime(String extension) => switch (extension.toLowerCase()) {
    'mp3' => 'audio/mpeg',
    'm4a' || 'mp4a' => 'audio/mp4',
    'wav' => 'audio/wav',
    'ogg' => 'audio/ogg',
    _ => throw FormatException('Unsupported audio format: .$extension'),
  };

  Future<void> _upload() async {
    if (_busy) return;
    final user = _db.auth.currentUser;
    if (user == null) return;
    final title = TextEditingController();
    final artist = TextEditingController();
    final album = TextEditingController();
    final contextText = TextEditingController();
    PlatformFile? file;
    bool permission = false;

    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: const Text('Add Lukenye recording'),
          content: SizedBox(width: 460, child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: title, maxLength: 160,
                  onChanged: (_) => setDialog(() {}),
                  decoration: const InputDecoration(labelText: 'Song / recording title')),
              TextField(controller: artist, maxLength: 160,
                  decoration: const InputDecoration(labelText: 'Performer / artist')),
              TextField(controller: album, maxLength: 160,
                  decoration: const InputDecoration(labelText: 'Album / collection (optional)')),
              TextField(controller: contextText, minLines: 2, maxLines: 5, maxLength: 2000,
                  decoration: const InputDecoration(labelText: 'Cultural context (optional)')),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await FilePicker.pickFile(
                    type: FileType.custom,
                    allowedExtensions: ['mp3', 'm4a', 'wav', 'ogg'],
                  );
                  if (picked != null) setDialog(() => file = picked);
                },
                icon: const Icon(Icons.audio_file_outlined),
                label: Text(file?.name ?? 'Choose audio recording'),
              ),
              if (file != null) Text(file!.name),
              CheckboxListTile(
                value: permission, contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (value) => setDialog(() => permission = value ?? false),
                title: const Text('Permission confirmed'),
                subtitle: const Text('The performer or rights holder has agreed to this recording being shared.'),
              ),
              const Text('Maximum file size: 50 MB. Uploads remain unpublished until an administrator publishes them.',
                  style: TextStyle(fontSize: 12)),
            ]),
          )),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: title.text.trim().isEmpty || file == null
                  ? null : () => Navigator.pop(dialogContext, true),
              child: const Text('Upload recording'),
            ),
          ],
        ),
      ),
    );

    if (accepted != true || file == null) {
      title.dispose(); artist.dispose(); album.dispose(); contextText.dispose();
      return;
    }

    setState(() => _busy = true);
    String? path;
    try {
      final bytes = await file!.readAsBytes();
      if (bytes.isEmpty || bytes.length > 50 * 1024 * 1024) {
        throw StateError('Audio files must be between 1 byte and 50 MB.');
      }
      final contentType = _mime(file!.extension ?? '');
      final safeName = file!.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      path = user.id + '/tracks/' +
          DateTime.now().microsecondsSinceEpoch.toString() + '-' + safeName;
      await _db.storage.from('lukenye-music').uploadBinary(
        path, bytes,
        fileOptions: FileOptions(contentType: contentType, upsert: false),
      );
      await _db.from('lukenye_music_tracks').insert({
        'title': title.text.trim(),
        'artist': artist.text.trim(),
        'album': album.text.trim(),
        'cultural_context': contextText.text.trim(),
        'audio_storage_path': path,
        'audio_url': null,
        'permission_confirmed': permission,
        'is_published': false,
        'created_by': user.id,
      });
      _message(permission
          ? 'Recording uploaded. It is ready for publication.'
          : 'Recording uploaded as a draft. Confirm permission before publishing.');
      _refresh();
    } catch (error) {
      if (path != null) {
        try { await _db.storage.from('lukenye-music').remove([path]); } catch (_) {}
      }
      _message('Upload failed: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
      title.dispose(); artist.dispose(); album.dispose(); contextText.dispose();
    }
  }

  Future<void> _edit(Map<String, dynamic> track) async {
    final title = TextEditingController(text: track['title']?.toString() ?? '');
    final artist = TextEditingController(text: track['artist']?.toString() ?? '');
    final album = TextEditingController(text: track['album']?.toString() ?? '');
    final contextText = TextEditingController(text: track['cultural_context']?.toString() ?? '');
    bool permission = track['permission_confirmed'] == true;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: const Text('Edit recording details'),
          content: SizedBox(width: 440, child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: title, maxLength: 160,
                  onChanged: (_) => setDialog(() {}),
                  decoration: const InputDecoration(labelText: 'Title')),
              TextField(controller: artist, maxLength: 160,
                  decoration: const InputDecoration(labelText: 'Artist / performer')),
              TextField(controller: album, maxLength: 160,
                  decoration: const InputDecoration(labelText: 'Album / collection')),
              TextField(controller: contextText, minLines: 2, maxLines: 5, maxLength: 2000,
                  decoration: const InputDecoration(labelText: 'Cultural context')),
              CheckboxListTile(
                value: permission, contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (value) => setDialog(() => permission = value ?? false),
                title: const Text('Permission confirmed'),
              ),
            ]),
          )),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel')),
            FilledButton(onPressed: title.text.trim().isEmpty
                ? null : () => Navigator.pop(dialogContext, true),
                child: const Text('Save changes')),
          ],
        ),
      ),
    );
    if (saved == true) {
      try {
        await _db.from('lukenye_music_tracks').update({
          'title': title.text.trim(), 'artist': artist.text.trim(),
          'album': album.text.trim(), 'cultural_context': contextText.text.trim(),
          'permission_confirmed': permission,
          if (!permission) 'is_published': false,
        }).eq('id', track['id'].toString());
        _message('Recording details updated.');
        _refresh();
      } catch (error) { _message('Could not update the recording: $error'); }
    }
    title.dispose(); artist.dispose(); album.dispose(); contextText.dispose();
  }

  Future<void> _publish(Map<String, dynamic> track) async {
    final publish = track['is_published'] != true;
    if (publish && track['permission_confirmed'] != true) {
      _message('Confirm performer or rights-holder permission before publishing.');
      return;
    }
    try {
      await _db.from('lukenye_music_tracks').update({'is_published': publish})
          .eq('id', track['id'].toString());
      _message(publish ? 'Recording published.' : 'Recording unpublished.');
      _refresh();
    } catch (error) { _message('Could not update publication status: $error'); }
  }

  Future<void> _preview(Map<String, dynamic> track) async {
    try {
      final path = track['audio_storage_path']?.toString();
      final url = path != null && path.isNotEmpty
          ? await _db.storage.from('lukenye-music').createSignedUrl(path, 900)
          : track['audio_url']?.toString();
      if (url == null || !url.startsWith('https://')) {
        _message('No playable audio file is attached to this recording.');
        return;
      }
      await _player.stop();
      await _player.play(UrlSource(url));
      if (mounted) setState(() => _playingId = track['id'].toString());
    } catch (error) { _message('Audio preview failed: $error'); }
  }

  Future<void> _stopPreview() async {
    await _player.stop();
    if (mounted) setState(() => _playingId = null);
  }

  Future<void> _delete(Map<String, dynamic> track) async {
    final yes = await showDialog<bool>(context: context, builder: (dialogContext) =>
      AlertDialog(
        title: const Text('Delete recording?'),
        content: Text('Delete "' + track['title'].toString() + '" and its stored audio file?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (yes != true) return;
    try {
      final paths = <String>[
        if ((track['audio_storage_path'] ?? '').toString().isNotEmpty)
          track['audio_storage_path'].toString(),
        if ((track['cover_storage_path'] ?? '').toString().isNotEmpty)
          track['cover_storage_path'].toString(),
      ];
      if (paths.isNotEmpty) await _db.storage.from('lukenye-music').remove(paths);
      await _db.from('lukenye_music_tracks').delete()
          .eq('id', track['id'].toString());
      _message('Recording deleted.');
      _refresh();
    } catch (error) { _message('Could not delete the recording: $error'); }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _access,
    builder: (context, auth) {
      if (auth.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (auth.data != true) {
        return const Center(child: Text('Music management is restricted to active administrators.'));
      }
      return Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Row(children: [
            const Expanded(child: Text('Lukenye music library',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
            IconButton(tooltip: 'Refresh music library', onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded)),
            FilledButton.icon(onPressed: _busy ? null : _upload,
                icon: const Icon(Icons.upload_file_rounded), label: const Text('Add recording')),
          ]),
        ),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(spacing: 8, children: [
            for (final value in ['all', 'published', 'drafts'])
              ChoiceChip(
                label: Text(value == 'all' ? 'All recordings' :
                    value == 'published' ? 'Published' : 'Unpublished'),
                selected: _filter == value,
                onSelected: (_) => setState(() => _filter = value),
              ),
          ]),
        ),
        Expanded(child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _tracks,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('Could not load the music library.'),
                TextButton(onPressed: _refresh, child: const Text('Retry')),
              ]));
            }
            final tracks = (snapshot.data ?? []).where((track) {
              if (_filter == 'published') return track['is_published'] == true;
              if (_filter == 'drafts') return track['is_published'] != true;
              return true;
            }).toList();
            if (tracks.isEmpty) return const Center(child: Text('No recordings in this view yet.'));
            return ListView.builder(
              padding: const EdgeInsets.all(16), itemCount: tracks.length,
              itemBuilder: (context, index) {
                final track = tracks[index];
                final published = track['is_published'] == true;
                final permission = track['permission_confirmed'] == true;
                final playing = _playingId == track['id'].toString();
                return Card(margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        const Icon(Icons.music_note_rounded, size: 28),
                        const SizedBox(width: 10),
                        Expanded(child: Text(track['title']?.toString() ?? 'Untitled',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
                        Chip(label: Text(published ? 'PUBLISHED' : 'DRAFT')),
                      ]),
                      Text([
                        if ((track['artist'] ?? '').toString().isNotEmpty) track['artist'].toString(),
                        if ((track['album'] ?? '').toString().isNotEmpty) track['album'].toString(),
                      ].join(' · ')),
                      if ((track['cultural_context'] ?? '').toString().isNotEmpty)
                        Padding(padding: const EdgeInsets.only(top: 6),
                            child: Text(track['cultural_context'].toString())),
                      const SizedBox(height: 8),
                      Row(children: [
                        Icon(permission ? Icons.verified_user_rounded : Icons.warning_amber_rounded,
                            size: 18, color: permission ? Colors.green : Theme.of(context).colorScheme.error),
                        const SizedBox(width: 6),
                        Expanded(child: Text(permission
                            ? 'Performer / rights-holder permission confirmed'
                            : 'Permission not confirmed — publication blocked')),
                      ]),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 4, children: [
                        OutlinedButton.icon(
                          onPressed: playing ? _stopPreview : () => _preview(track),
                          icon: Icon(playing ? Icons.stop_rounded : Icons.play_arrow_rounded),
                          label: Text(playing ? 'Stop preview' : 'Preview')),
                        OutlinedButton.icon(onPressed: () => _edit(track),
                          icon: const Icon(Icons.edit_outlined), label: const Text('Edit details')),
                        if (!published)
                          FilledButton.icon(
                            onPressed: permission ? () => _publish(track) : null,
                            icon: const Icon(Icons.publish_rounded), label: const Text('Publish'))
                        else
                          OutlinedButton.icon(onPressed: () => _publish(track),
                            icon: const Icon(Icons.unpublished_outlined), label: const Text('Unpublish')),
                        if (!published)
                          TextButton.icon(onPressed: () => _delete(track),
                            icon: const Icon(Icons.delete_outline_rounded), label: const Text('Delete')),
                      ]),
                    ]),
                  ),
                );
              },
            );
          },
        )),
        if (_busy) const LinearProgressIndicator(),
      ]);
    },
  );
}

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminMusicManagerPage extends StatefulWidget {
  const AdminMusicManagerPage({super.key});

  @override
  State<AdminMusicManagerPage> createState() => _AdminMusicManagerPageState();
}

class _AdminMusicManagerPageState extends State<AdminMusicManagerPage> {
  final SupabaseClient db = Supabase.instance.client;
  late Future<bool> access = _checkAccess();
  late Future<List<Map<String, dynamic>>> tracks = _loadTracks();
  bool busy = false;
  String progressLabel = '';

  Future<bool> _checkAccess() async {
    final user = db.auth.currentUser;
    if (user == null) return false;
    final profile = await db.from('profiles').select('role,status')
        .eq('id', user.id).maybeSingle();
    return profile != null &&
        ['admin', 'super_admin'].contains(profile['role']) &&
        profile['status'] == 'active';
  }

  Future<List<Map<String, dynamic>>> _loadTracks() async {
    final rows = await db.from('lukenye_music_tracks')
        .select('id,title,artist,album,cultural_context,audio_url,cover_image_url,audio_storage_path,cover_storage_path,is_published,permission_confirmed,created_at')
        .order('created_at', ascending: false)
        .limit(200);
    final items = rows.map((row) => Map<String, dynamic>.from(row)).toList();
    for (final item in items) {
      final path = item['cover_storage_path']?.toString();
      if (path != null && path.isNotEmpty) {
        item['cover_image_url'] = await db.storage.from('lukenye-music').createSignedUrl(path, 3600);
      }
    }
    return items;
  }

  void refresh() {
    if (!mounted) return;
    setState(() {
      access = _checkAccess();
      tracks = _loadTracks();
    });
  }

  void message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  String _audioMime(String extension) => switch (extension.toLowerCase()) {
    'mp3' => 'audio/mpeg',
    'm4a' => 'audio/mp4',
    'wav' => 'audio/wav',
    'ogg' => 'audio/ogg',
    _ => throw const FormatException('Choose an MP3, M4A, WAV or OGG recording.'),
  };

  String _imageMime(String extension) => switch (extension.toLowerCase()) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
    _ => throw const FormatException('Choose a JPG, PNG or WebP cover image.'),
  };

  Future<PlatformFile?> _pickFile(List<String> extensions) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: extensions,
      withData: true,
      allowMultiple: false,
    );
    if (!mounted || result == null || result.files.isEmpty) return null;
    final file = result.files.single;
    if (file.bytes == null || file.size <= 0) {
      message('The selected file could not be read.');
      return null;
    }
    return file;
  }

  Future<void> _editTrack({Map<String, dynamic>? existing}) async {
    if (busy) return;
    final title = TextEditingController(text: existing?['title']?.toString() ?? '');
    final artist = TextEditingController(text: existing?['artist']?.toString() ?? '');
    final album = TextEditingController(text: existing?['album']?.toString() ?? '');
    PlatformFile? audioFile;
    PlatformFile? coverFile;
    bool permissionConfirmed = existing?['permission_confirmed'] == true;
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add music track' : 'Edit music track'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: title,
                      maxLength: 160,
                      decoration: const InputDecoration(labelText: 'Song title'),
                      validator: (value) => (value == null || value.trim().isEmpty)
                          ? 'Enter the song title.' : null,
                    ),
                    TextFormField(
                      controller: artist,
                      maxLength: 160,
                      decoration: const InputDecoration(labelText: 'Artist'),
                      validator: (value) => (value == null || value.trim().isEmpty)
                          ? 'Enter the artist.' : null,
                    ),
                    TextFormField(
                      controller: album,
                      maxLength: 160,
                      decoration: const InputDecoration(labelText: 'Album'),
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Audio recording', style: Theme.of(dialogContext).textTheme.titleSmall),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await _pickFile(['mp3', 'm4a', 'wav', 'ogg']);
                        if (picked != null && dialogContext.mounted) {
                          setDialogState(() => audioFile = picked);
                        }
                      },
                      icon: const Icon(Icons.audio_file_outlined),
                      label: Text(audioFile?.name ?? (existing == null
                          ? 'Choose audio file (required)'
                          : 'Replace audio file (optional)')),
                    ),
                    if (audioFile != null) ...[
                      Text(audioFile!.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      if (audioFile!.path != null)
                        _LocalAudioPreview(path: audioFile!.path!),
                    ] else if (existing != null)
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text('The current recording will be kept.', style: TextStyle(fontSize: 12)),
                      ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Album cover', style: Theme.of(dialogContext).textTheme.titleSmall),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await _pickFile(['jpg', 'jpeg', 'png', 'webp']);
                        if (picked != null && dialogContext.mounted) {
                          if (picked.size > 5 * 1024 * 1024) {
                            message('Cover images must be 5 MB or smaller.');
                            return;
                          }
                          setDialogState(() => coverFile = picked);
                        }
                      },
                      icon: const Icon(Icons.image_outlined),
                      label: Text(coverFile?.name ?? 'Choose cover image (optional)'),
                    ),
                    if (coverFile != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.memory(coverFile!.bytes!, height: 112, width: 112, fit: BoxFit.cover),
                        ),
                      )
                    else if ((existing?['cover_image_url'] as String?)?.isNotEmpty == true)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Image.network(existing!['cover_image_url'] as String,
                          height: 112, width: 112, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Icon(Icons.image_not_supported_outlined)),
                      ),
                    const SizedBox(height: 10),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: permissionConfirmed,
                      onChanged: (value) => setDialogState(() => permissionConfirmed = value == true),
                      title: const Text('Permission confirmed'),
                      subtitle: const Text('I confirm permission from the performer or rights holder to publish this recording.'),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (formKey.currentState?.validate() != true) return;
                if (existing == null && audioFile == null) {
                  message('Choose an audio recording before saving.');
                  return;
                }
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Save track'),
            ),
          ],
        ),
      ),
    );

    if (saved != true) {
      title.dispose();
      artist.dispose();
      album.dispose();
      return;
    }

    setState(() {
      busy = true;
      progressLabel = 'Preparing music files…';
    });
    final user = db.auth.currentUser;
    String? newAudioPath;
    String? newCoverPath;
    try {
      if (user == null) throw StateError('Your session expired. Sign in again.');

      var audioUrl = existing?['audio_url']?.toString();
      var audioPath = existing?['audio_storage_path']?.toString();
      final existingCoverPath = existing?['cover_storage_path']?.toString();
      var coverUrl = (existingCoverPath == null || existingCoverPath.isEmpty)
          ? (existing?['cover_image_url']?.toString())
          : null;
      var coverPath = existingCoverPath;

      if (audioFile != null) {
        final file = audioFile!;
        if (file.size > 50 * 1024 * 1024) throw StateError('Audio files must be 50 MB or smaller.');
        final extension = (file.extension ?? '').toLowerCase();
        final contentType = _audioMime(extension);
        final safeName = file.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
        newAudioPath = '${user.id}/audio/${DateTime.now().microsecondsSinceEpoch}-$safeName';
        setState(() => progressLabel = 'Uploading audio recording…');
        final bucket = db.storage.from('lukenye-music');
        await bucket.uploadBinary(newAudioPath!, file.bytes!,
          fileOptions: FileOptions(contentType: contentType, upsert: false));
        audioUrl = null;
        audioPath = newAudioPath;
      }

      if (coverFile != null) {
        final file = coverFile!;
        final extension = (file.extension ?? '').toLowerCase();
        final contentType = _imageMime(extension);
        final safeName = file.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
        newCoverPath = '${user.id}/covers/${DateTime.now().microsecondsSinceEpoch}-$safeName';
        setState(() => progressLabel = 'Uploading album cover…');
        final bucket = db.storage.from('lukenye-music');
        await bucket.uploadBinary(newCoverPath!, file.bytes!,
          fileOptions: FileOptions(contentType: contentType, upsert: false));
        coverUrl = null;
        coverPath = newCoverPath;
      }

      if ((audioPath == null || audioPath.isEmpty) && (audioUrl == null || audioUrl.isEmpty)) {
        throw StateError('An audio recording is required.');
      }
      setState(() => progressLabel = 'Saving track details…');
      final payload = <String, dynamic>{
        'title': title.text.trim(),
        'artist': artist.text.trim(),
        'album': album.text.trim(),
        'audio_url': audioUrl,
        'audio_storage_path': audioPath,
        'cover_image_url': (coverUrl?.isNotEmpty ?? false) ? coverUrl : null,
        'cover_storage_path': coverPath,
        'permission_confirmed': permissionConfirmed,
      };

      if (existing == null) {
        await db.from('lukenye_music_tracks').insert({
          ...payload,
          'cultural_context': '',
          'is_published': false,
          'created_by': user.id,
        });
      } else {
        await db.from('lukenye_music_tracks').update(payload)
            .eq('id', existing['id'].toString());
      }

      final oldAudio = existing?['audio_storage_path']?.toString();
      final oldCover = existing?['cover_storage_path']?.toString();
      final pathsToRemove = <String>[
        if (oldAudio != null && oldAudio.isNotEmpty && oldAudio != audioPath) oldAudio,
        if (oldCover != null && oldCover.isNotEmpty && oldCover != coverPath) oldCover,
      ];
      if (pathsToRemove.isNotEmpty) {
        try { await db.storage.from('lukenye-music').remove(pathsToRemove); } catch (_) {}
      }
      message(existing == null ? 'Track uploaded as unpublished.' : 'Track updated.');
      refresh();
    } catch (error) {
      final cleanup = <String>[
        if (newAudioPath != null) newAudioPath!,
        if (newCoverPath != null) newCoverPath!,
      ];
      if (cleanup.isNotEmpty) {
        try { await db.storage.from('lukenye-music').remove(cleanup); } catch (_) {}
      }
      message('Could not save music track: $error');
    } finally {
      if (mounted) setState(() { busy = false; progressLabel = ''; });
      title.dispose();
      artist.dispose();
      album.dispose();
    }
  }

  Future<void> _setPublished(Map<String, dynamic> track, bool publish) async {
    if (busy) return;
    if (publish && track['permission_confirmed'] != true) {
      message('Confirm performer or rights-holder permission before publishing.');
      return;
    }
    setState(() { busy = true; progressLabel = publish ? 'Publishing track…' : 'Unpublishing track…'; });
    try {
      await db.from('lukenye_music_tracks')
          .update({'is_published': publish})
          .eq('id', track['id'].toString());
      message(publish ? 'Track published.' : 'Track unpublished.');
      refresh();
    } catch (error) {
      message('Could not update track status: $error');
    } finally {
      if (mounted) setState(() { busy = false; progressLabel = ''; });
    }
  }

  Future<void> _deleteTrack(Map<String, dynamic> track) async {
    if (busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove music track?'),
        content: Text('Permanently remove "${track['title']}" and its uploaded audio and cover files?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() { busy = true; progressLabel = 'Removing track…'; });
    try {
      await db.from('lukenye_music_tracks').delete().eq('id', track['id'].toString());
      final paths = <String>[
        if ((track['audio_storage_path'] as String?)?.isNotEmpty == true) track['audio_storage_path'] as String,
        if ((track['cover_storage_path'] as String?)?.isNotEmpty == true) track['cover_storage_path'] as String,
      ];
      if (paths.isNotEmpty) {
        try { await db.storage.from('lukenye-music').remove(paths); } catch (_) {}
      }
      message('Track removed.');
      refresh();
    } catch (error) {
      message('Could not remove track: $error');
    } finally {
      if (mounted) setState(() { busy = false; progressLabel = ''; });
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: access,
    builder: (context, auth) {
      if (!auth.hasData) return const Center(child: CircularProgressIndicator());
      if (auth.data != true) return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Music management is restricted to active administrators.',
            textAlign: TextAlign.center),
        ),
      );
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Lukenye music library', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
                    SizedBox(height: 3),
                    Text('Upload recordings, review details and control publication.', style: TextStyle(fontSize: 12)),
                  ]),
                ),
                FilledButton.icon(
                  onPressed: busy ? null : () => _editTrack(),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add track'),
                ),
              ],
            ),
          ),
          if (busy) const LinearProgressIndicator(),
          if (busy && progressLabel.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Align(alignment: Alignment.centerLeft, child: Text(progressLabel, style: const TextStyle(fontSize: 12))),
            ),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: tracks,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('Could not load the music catalogue.'),
                      TextButton(onPressed: refresh, child: const Text('Retry')),
                    ]),
                  ));
                }
                final items = snapshot.data ?? const <Map<String, dynamic>>[];
                if (items.isEmpty) return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No music tracks have been added yet.'),
                  ),
                );
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final published = item['is_published'] == true;
                    final cover = item['cover_image_url']?.toString();
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: cover != null && cover.isNotEmpty
                                ? Image.network(cover, width: 76, height: 76, fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => _coverFallback())
                                : _coverFallback(),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(item['title']?.toString() ?? 'Untitled track',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                            Text([
                              item['artist']?.toString() ?? '',
                              if ((item['album']?.toString() ?? '').isNotEmpty) item['album'].toString(),
                            ].where((value) => value.isNotEmpty).join(' · ')),
                            const SizedBox(height: 5),
                            Wrap(spacing: 6, runSpacing: 4, children: [
                              Chip(label: Text(published ? 'PUBLISHED' : 'UNPUBLISHED')),
                              if (item['permission_confirmed'] != true)
                                const Chip(label: Text('PERMISSION PENDING')),
                            ]),
                            Wrap(spacing: 4, children: [
                              TextButton.icon(
                                onPressed: busy ? null : () => _editTrack(existing: item),
                                icon: const Icon(Icons.edit_outlined, size: 18),
                                label: const Text('Edit'),
                              ),
                              TextButton.icon(
                                onPressed: busy ? null : () => _setPublished(item, !published),
                                icon: Icon(published ? Icons.visibility_off_outlined : Icons.publish_outlined, size: 18),
                                label: Text(published ? 'Unpublish' : 'Publish'),
                              ),
                              TextButton.icon(
                                onPressed: busy ? null : () => _deleteTrack(item),
                                icon: const Icon(Icons.delete_outline, size: 18),
                                label: const Text('Remove'),
                              ),
                            ]),
                          ])),
                        ]),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      );
    },
  );

  Widget _coverFallback() => Container(
    width: 76,
    height: 76,
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    child: Icon(Icons.music_note_rounded, color: Theme.of(context).colorScheme.primary),
  );
}

class _LocalAudioPreview extends StatefulWidget {
  const _LocalAudioPreview({required this.path});
  final String path;

  @override
  State<_LocalAudioPreview> createState() => _LocalAudioPreviewState();
}

class _LocalAudioPreviewState extends State<_LocalAudioPreview> {
  final AudioPlayer player = AudioPlayer();
  bool playing = false;

  Future<void> toggle() async {
    try {
      if (playing) {
        await player.stop();
        if (mounted) setState(() => playing = false);
      } else {
        await player.play(DeviceFileSource(widget.path));
        if (mounted) setState(() => playing = true);
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Audio preview could not be played on this device.')),
      );
    }
  }

  @override
  void dispose() {
    player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: toggle,
      icon: Icon(playing ? Icons.stop_circle_outlined : Icons.play_circle_outline),
      label: Text(playing ? 'Stop preview' : 'Preview selected audio'),
    ),
  );
}

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

class AdminMediaManagerPage extends StatefulWidget {
  const AdminMediaManagerPage({super.key});
  @override
  State<AdminMediaManagerPage> createState() => _AdminMediaManagerPageState();
}

class _AdminMediaManagerPageState extends State<AdminMediaManagerPage> {
  final db = Supabase.instance.client;
  late Future<bool> access = _checkAccess();
  late Future<List<Map<String, dynamic>>> assets = _load();
  String area = 'all';
  bool busy = false;

  Future<bool> _checkAccess() async {
    final user = db.auth.currentUser;
    if (user == null) return false;
    final row = await db.from('profiles').select('role,status')
        .eq('id', user.id).maybeSingle();
    return row != null && row['role'] == 'super_admin' && row['status'] == 'active';
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final rows = await db.from('admin_media_assets').select()
        .order('created_at', ascending: false).limit(200);
    return rows.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  void refresh() => setState(() { access = _checkAccess(); assets = _load(); });

  void message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  String mime(String ext) => switch (ext.toLowerCase()) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
    'mp3' => 'audio/mpeg',
    'm4a' || 'mp4a' => 'audio/mp4',
    'wav' => 'audio/wav',
    'ogg' => 'audio/ogg',
    'mp4' => 'video/mp4',
    'webm' => 'video/webm',
    'mov' => 'video/quicktime',
    _ => throw FormatException('Unsupported file extension: .$ext'),
  };

  Future<void> upload() async {
    if (busy) return;
    final user = db.auth.currentUser;
    if (user == null) return;
    final title = TextEditingController();
    final description = TextEditingController();
    String target = 'learn';
    String? targetRecordId;
    String? targetRecordType;
    List<Map<String, dynamic>> lessonTargets = [];
    List<Map<String, dynamic>> newsTargets = [];
    try {
      final results = await Future.wait([
        db.from('learning_lessons').select(
          'id,title,review_status,is_demo,learning_courses!inner(status,review_status,is_demo)',
        )
            .eq('status', 'published')
            .eq('learning_courses.status', 'published')
            .order('lesson_order'),
        db.from('app_news').select('id,title')
            .eq('is_published', true)
            .lte('published_at', DateTime.now().toUtc().toIso8601String())
            .order('published_at', ascending: false),
      ]);
      lessonTargets = results[0].where((row) {
        final course = Map<String, dynamic>.from(row['learning_courses'] as Map);
        final lessonReview = row['review_status'];
        final lessonIsDemo = row['is_demo'] == true;
        final courseReview = course['review_status'];
        final courseIsDemo = course['is_demo'] == true;
        final lessonIsLearnerVisible =
            (lessonReview == 'approved' && !lessonIsDemo) ||
            (lessonReview == 'demo' && lessonIsDemo);
        final courseIsLearnerVisible =
            (courseReview == 'approved' && !courseIsDemo) ||
            (courseReview == 'demo' && courseIsDemo);
        return lessonIsLearnerVisible && courseIsLearnerVisible;
      }).map((row) => Map<String, dynamic>.from(row)).toList();
      newsTargets = results[1].map((row) => Map<String, dynamic>.from(row)).toList();
    } catch (error) {
      title.dispose();
      description.dispose();
      message('Could not load destination records: $error');
      return;
    }
    PlatformFile? file;
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) =>
      StatefulBuilder(builder: (ctx, setDialog) => AlertDialog(
        title: const Text('Upload media'),
        content: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: title, maxLength: 160, onChanged: (_) => setDialog(() {}), decoration: const InputDecoration(labelText: 'Title')),
          TextField(controller: description, maxLines: 3, decoration: const InputDecoration(labelText: 'Description')),
          DropdownButtonFormField<String>(
            value: target, decoration: const InputDecoration(labelText: 'Destination'),
            items: const [
              DropdownMenuItem(value: 'learn', child: Text('Learn')),
              DropdownMenuItem(value: 'explore', child: Text('Explore')),
              DropdownMenuItem(value: 'news', child: Text('News')),
            ],
            onChanged: (v) => setDialog(() {
              target = v ?? target;
              targetRecordId = null;
              targetRecordType = null;
            }),
          ),
          if (target != 'explore') ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<String?>(
              value: targetRecordId,
              hint: const Text('Entire section'),
              isExpanded: true,
              decoration: InputDecoration(
                labelText: target == 'learn' ? 'Attach to lesson' : 'Attach to news article',
                helperText: 'Leave empty to show this media across the whole section.',
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Entire section'),
                ),
                for (final record in target == 'learn' ? lessonTargets : newsTargets)
                  DropdownMenuItem<String?>(
                    value: record['id'].toString(),
                    child: Text(record['title'].toString(), overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (value) => setDialog(() {
                targetRecordId = value;
                targetRecordType = value == null
                    ? null
                    : target == 'learn' ? 'learning_lesson' : 'news_article';
              }),
            ),
          ] else
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Explore media is shown across the Explore section.'),
            ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: const Icon(Icons.attach_file),
            label: Text(file?.name ?? 'Choose image, audio or video'),
            onPressed: () async {
              final picked = await FilePicker.pickFile(
                type: FileType.custom,
                allowedExtensions: ['jpg','jpeg','png','webp','mp3','m4a','mp4a','wav','ogg','mp4','webm','mov'],
              );
              if (picked != null) setDialog(() => file = picked);
            },
          ),
          if (file != null) Text(file!.name),
          const Text('Maximum 50 MB. Uploads remain unpublished until reviewed.', style: TextStyle(fontSize: 12)),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: title.text.trim().length < 2 || file == null ? null : () => Navigator.pop(ctx, true),
            child: const Text('Upload'),
          ),
        ],
      )),
    );
    if (confirmed != true || file == null) { title.dispose(); description.dispose(); return; }

    setState(() => busy = true);
    String? path;
    try {
      final fileSize = file!.lengthSync() ?? await file!.length();
      if (fileSize <= 0 || fileSize > 50 * 1024 * 1024) {
        throw StateError('File must be between 1 byte and 50 MB.');
      }
      final bytes = await file!.readAsBytes();
      if (bytes.length != fileSize) {
        throw StateError('The selected file could not be read completely.');
      }
      final contentType = mime(file!.extension ?? '');
      final kind = contentType.startsWith('image/') ? 'image' : contentType.startsWith('audio/') ? 'audio' : 'video';
      final safe = file!.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      path = '${user.id}/$target/${DateTime.now().microsecondsSinceEpoch}-$safe';
      await db.storage.from('admin-media').uploadBinary(path, bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: false));
      await db.from('admin_media_assets').insert({
        'title': title.text.trim(), 'description': description.text.trim(),
        'target_area': target,
        'target_record_type': targetRecordType,
        'target_record_id': targetRecordId,
        'media_type': kind, 'mime_type': contentType,
        'file_size_bytes': bytes.length, 'bucket_id': 'admin-media',
        'storage_path': path, 'review_status': 'pending',
        'is_published': false, 'created_by': user.id,
      });
      message('Upload saved and awaiting verification.');
      refresh();
    } catch (error) {
      if (path != null) {
        try { await db.storage.from('admin-media').remove([path]); } catch (_) {}
      }
      message('Upload failed: $error');
    } finally {
      if (mounted) setState(() => busy = false);
      title.dispose(); description.dispose();
    }
  }

  Future<void> transition(Map<String, dynamic> item, String action) async {
    final user = db.auth.currentUser;
    if (user == null) return;
    final status = item['review_status'];
    final now = DateTime.now().toUtc().toIso8601String();
    Map<String, dynamic>? patch;
    if (action == 'verify' && status == 'pending') {
      patch = {'review_status':'verified','reviewed_by':user.id,'reviewed_at':now};
    } else if (action == 'approve' && status == 'verified') {
      patch = {'review_status':'approved','reviewed_by':user.id,'reviewed_at':now};
    } else if (action == 'reject' && ['pending','verified'].contains(status)) {
      patch = {'review_status':'rejected','is_published':false,'reviewed_by':user.id,'reviewed_at':now};
    } else if (action == 'publish' && status == 'approved') {
      patch = {'is_published':true,'published_at':now};
    } else if (action == 'unpublish' && item['is_published'] == true) {
      patch = {'is_published':false,'published_at':null};
    }
    if (patch == null) return;
    try {
      await db.from('admin_media_assets').update(patch).eq('id', item['id'].toString());
      message('Media status updated.'); refresh();
    } catch (error) { message('Update failed: $error'); }
  }

  Future<void> deleteItem(Map<String, dynamic> item) async {
    if (item['is_published'] == true) { message('Unpublish this item before deleting.'); return; }
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Delete media?'),
      content: Text('Delete "${item['title']}" and its stored file?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
      ],
    ));
    if (yes != true) return;
    try {
      await db.storage.from('admin-media').remove([item['storage_path'].toString()]);
      await db.from('admin_media_assets').delete().eq('id', item['id'].toString());
      message('Media deleted.'); refresh();
    } catch (error) { message('Delete failed: $error'); }
  }

  Future<String> signed(String path) => db.storage.from('admin-media').createSignedUrl(path, 900);

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: access,
    builder: (context, auth) {
      if (!auth.hasData) return const Center(child: CircularProgressIndicator());
      if (auth.data != true) return const Center(child: Text('Restricted to active super administrators.'));
      return Column(children: [
        Padding(padding: const EdgeInsets.all(12), child: Row(children: [
          const Expanded(child: Text('Media library', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
          IconButton(onPressed: refresh, icon: const Icon(Icons.refresh)),
          FilledButton.icon(onPressed: busy ? null : upload, icon: const Icon(Icons.upload), label: const Text('Upload')),
        ])),
        Wrap(spacing: 8, children: [
          for (final value in ['all','learn','explore','news'])
            ChoiceChip(label: Text(value.toUpperCase()), selected: area == value, onSelected: (_) => setState(() => area = value)),
        ]),
        Expanded(child: FutureBuilder<List<Map<String, dynamic>>>(
          future: assets,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
            if (snapshot.hasError) return Center(child: Text('Could not load media: ${snapshot.error}'));
            final rows = (snapshot.data ?? []).where((e) => area == 'all' || e['target_area'] == area).toList();
            if (rows.isEmpty) return const Center(child: Text('No media uploaded yet.'));
            return ListView.builder(
              padding: const EdgeInsets.all(14), itemCount: rows.length,
              itemBuilder: (context, index) {
                final item = rows[index];
                return _MediaCard(
                  item: item, preview: signed(item['storage_path'].toString()),
                  onAction: (action) => transition(item, action),
                  onDelete: () => deleteItem(item),
                );
              },
            );
          },
        )),
        if (busy) const LinearProgressIndicator(),
      ]);
    },
  );
}

class _MediaCard extends StatelessWidget {
  const _MediaCard({required this.item, required this.preview, required this.onAction, required this.onDelete});
  final Map<String, dynamic> item;
  final Future<String> preview;
  final Future<void> Function(String) onAction;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final status = item['review_status'].toString();
    final published = item['is_published'] == true;
    return Card(margin: const EdgeInsets.only(bottom: 12), child: Padding(
      padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(item['title'].toString(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
          Chip(label: Text(status.toUpperCase())),
        ]),
        Text('${item['target_area'].toString().toUpperCase()} · ${item['media_type']} · ${((item['file_size_bytes'] as num).toInt()/1048576).toStringAsFixed(1)} MB'),
        if (item['target_record_id'] != null)
          Text('Attached to: ${item['target_record_type'] == 'learning_lesson' ? 'lesson' : 'news article'}',
              style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600)),
        if ((item['description'] ?? '').toString().isNotEmpty) Text(item['description'].toString()),
        const SizedBox(height: 8),
        FutureBuilder<String>(future: preview, builder: (context, snap) {
          if (snap.hasError) return const Text('Preview unavailable.');
          if (!snap.hasData) return const LinearProgressIndicator();
          return _Preview(url: snap.data!, type: item['media_type'].toString());
        }),
        Wrap(spacing: 8, children: [
          if (status == 'pending') OutlinedButton(onPressed: () => onAction('verify'), child: const Text('Mark verified')),
          if (status == 'verified') FilledButton(onPressed: () => onAction('approve'), child: const Text('Approve')),
          if (status == 'pending' || status == 'verified') TextButton(onPressed: () => onAction('reject'), child: const Text('Reject')),
          if (status == 'approved' && !published) FilledButton(onPressed: () => onAction('publish'), child: const Text('Publish')),
          if (published) OutlinedButton(onPressed: () => onAction('unpublish'), child: const Text('Unpublish')),
          if (!published) IconButton(onPressed: onDelete, icon: const Icon(Icons.delete_outline), tooltip: 'Delete'),
        ]),
      ]),
    ));
  }
}

class _Preview extends StatefulWidget {
  const _Preview({required this.url, required this.type});
  final String url;
  final String type;
  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  VideoPlayerController? video;
  final audio = AudioPlayer();
  bool playing = false;

  @override
  void initState() {
    super.initState();
    if (widget.type == 'video') {
      video = VideoPlayerController.networkUrl(Uri.parse(widget.url))
        ..initialize().then((_) { if (mounted) setState(() {}); });
    }
    audio.onPlayerStateChanged.listen((state) {
      if (mounted) setState(() => playing = state == PlayerState.playing);
    });
  }

  @override
  void dispose() { video?.dispose(); audio.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    if (widget.type == 'image') return AspectRatio(
      aspectRatio: 16 / 9,
      child: ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Image.network(widget.url, width: double.infinity, height: double.infinity,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => const Center(child: Text('Image preview unavailable.'))),
      ),
    );
    if (widget.type == 'video') {
      if (video == null || !video!.value.isInitialized) return const SizedBox(height: 90, child: Center(child: CircularProgressIndicator()));
      return Column(children: [
        AspectRatio(aspectRatio: video!.value.aspectRatio, child: VideoPlayer(video!)),
        IconButton(onPressed: () => setState(() => video!.value.isPlaying ? video!.pause() : video!.play()),
            icon: Icon(video!.value.isPlaying ? Icons.pause : Icons.play_arrow)),
      ]);
    }
    return Row(children: [
      IconButton(onPressed: () async {
        if (playing) { await audio.pause(); } else { await audio.play(UrlSource(widget.url)); }
      }, icon: Icon(playing ? Icons.pause_circle : Icons.play_circle)),
      const Text('Audio preview'),
    ]);
  }
}

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

class PublishedAdminMediaSection extends StatefulWidget {
  const PublishedAdminMediaSection({super.key, required this.area, this.targetRecordId});
  final String area;
  final String? targetRecordId;

  @override
  State<PublishedAdminMediaSection> createState() => _PublishedAdminMediaSectionState();
}

class _PublishedAdminMediaSectionState extends State<PublishedAdminMediaSection> {
  late Future<List<Map<String, dynamic>>> _items;

  @override
  void initState() {
    super.initState();
    _items = _load();
  }

  @override
  void didUpdateWidget(covariant PublishedAdminMediaSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.area != widget.area ||
        oldWidget.targetRecordId != widget.targetRecordId) {
      _items = _load();
    }
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final client = Supabase.instance.client;
    final baseQuery = client.from('admin_media_assets')
        .select('id,title,description,media_type,mime_type,storage_path,published_at')
        .eq('target_area', widget.area)
        .eq('review_status', 'approved')
        .eq('is_published', true);
    final targetId = widget.targetRecordId;
    final rows = targetId == null
        ? await baseQuery
            .isFilter('target_record_id', null)
            .order('published_at', ascending: false)
            .limit(12)
        : await Future.wait([
            baseQuery
                .isFilter('target_record_id', null)
                .order('published_at', ascending: false)
                .limit(12),
            client.from('admin_media_assets')
                .select('id,title,description,media_type,mime_type,storage_path,published_at')
                .eq('target_area', widget.area)
                .eq('review_status', 'approved')
                .eq('is_published', true)
                .eq('target_record_id', targetId)
                .order('published_at', ascending: false)
                .limit(12),
          ]).then((groups) => groups.expand((group) => group).toList());
    rows.sort((a, b) => (b['published_at'] as String)
        .compareTo(a['published_at'] as String));
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  void _retry() => setState(() => _items = _load());

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(
    future: _items,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(children: [
            const Expanded(child: Text('Official media could not be loaded.')),
            TextButton(onPressed: _retry, child: const Text('Retry')),
          ]),
        );
      }
      if (snapshot.hasData && snapshot.data!.isEmpty) return const SizedBox.shrink();
      if (!snapshot.hasData) return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12), child: LinearProgressIndicator());
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Official ' + widget.area[0].toUpperCase() + widget.area.substring(1) + ' media',
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        for (final item in snapshot.data!) _PublishedMediaTile(
          key: ValueKey(item['id']), item: item),
        const SizedBox(height: 14),
      ]);
    },
  );
}

class _PublishedMediaTile extends StatefulWidget {
  const _PublishedMediaTile({super.key, required this.item});
  final Map<String, dynamic> item;

  @override
  State<_PublishedMediaTile> createState() => _PublishedMediaTileState();
}

class _PublishedMediaTileState extends State<_PublishedMediaTile> {
  late Future<String> _signedUrl;

  @override
  void initState() {
    super.initState();
    _signedUrl = _createSignedUrl();
  }

  @override
  void didUpdateWidget(covariant _PublishedMediaTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item['storage_path'] != widget.item['storage_path']) {
      _signedUrl = _createSignedUrl();
    }
  }

  Future<String> _createSignedUrl() => Supabase.instance.client.storage
      .from('admin-media')
      .createSignedUrl(widget.item['storage_path'].toString(), 900);

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: _signedUrl,
    builder: (context, snapshot) {
      final item = widget.item;
      final type = item['media_type'].toString();
      return Card(elevation: 0, child: ListTile(
        leading: Icon(type == 'image' ? Icons.image_outlined :
            type == 'audio' ? Icons.headphones : Icons.play_circle_outline, size: 30),
        title: Text(item['title'].toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(snapshot.hasError
            ? 'Preview unavailable. Retry to request a fresh link.'
            : item['description']?.toString() ?? ''),
        trailing: snapshot.hasData
            ? IconButton(
                tooltip: 'Preview media', icon: const Icon(Icons.play_arrow_rounded),
                onPressed: () => showDialog<void>(context: context, builder: (_) => AlertDialog(
                  title: Text(item['title'].toString()),
                  content: SizedBox(width: 520, child: _PublishedMediaPreview(
                    url: snapshot.data!, type: type)),
                )),
              )
            : snapshot.hasError
                ? IconButton(
                    tooltip: 'Retry media link',
                    icon: const Icon(Icons.refresh_rounded),
                    onPressed: () => setState(() => _signedUrl = _createSignedUrl()),
                  )
                : const SizedBox(width: 20, height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2)),
      ));
    },
  );
}

class _PublishedMediaPreview extends StatefulWidget {
  const _PublishedMediaPreview({required this.url, required this.type});
  final String url;
  final String type;
  @override
  State<_PublishedMediaPreview> createState() => _PublishedMediaPreviewState();
}

class _PublishedMediaPreviewState extends State<_PublishedMediaPreview> {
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
    if (widget.type == 'image') return Image.network(widget.url, fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => const Text('Image unavailable.'));
    if (widget.type == 'video') {
      if (video == null || !video!.value.isInitialized) {
        return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
      }
      return Column(mainAxisSize: MainAxisSize.min, children: [
        AspectRatio(aspectRatio: video!.value.aspectRatio, child: VideoPlayer(video!)),
        IconButton(onPressed: () => setState(() =>
            video!.value.isPlaying ? video!.pause() : video!.play()),
            icon: Icon(video!.value.isPlaying ? Icons.pause : Icons.play_arrow)),
      ]);
    }
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(onPressed: () async {
        if (playing) { await audio.pause(); } else { await audio.play(UrlSource(widget.url)); }
      }, icon: Icon(playing ? Icons.pause_circle : Icons.play_circle)),
      const Text('Audio recording'),
    ]);
  }
}


/// Opens the exact published asset from an in-app notification.
class PublishedAdminMediaPage extends StatefulWidget {
  const PublishedAdminMediaPage({super.key, required this.assetId});
  final String assetId;

  @override
  State<PublishedAdminMediaPage> createState() => _PublishedAdminMediaPageState();
}

class _PublishedAdminMediaPageState extends State<PublishedAdminMediaPage> {
  late Future<Map<String, dynamic>?> asset = _load();

  Future<Map<String, dynamic>?> _load() async {
    final row = await Supabase.instance.client.from('admin_media_assets')
        .select('id,title,description,media_type,storage_path,target_area')
        .eq('id', widget.assetId)
        .eq('review_status', 'approved')
        .eq('is_published', true)
        .maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Published media')),
    body: FutureBuilder<Map<String, dynamic>?>(
      future: asset,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: TextButton(
            onPressed: () => setState(() => asset = _load()),
            child: const Text('Could not load media. Retry'),
          ));
        }
        final item = snapshot.data;
        if (item == null) return const Center(child: Text('This media is no longer available.'));
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(item['title'].toString(), style: Theme.of(context).textTheme.headlineSmall),
            if (item['description'] != null) Text(item['description'].toString()),
            _PublishedMediaTile(item: item),
          ],
        );
      },
    ),
  );
}

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

class VideosPage extends StatefulWidget {
  const VideosPage({super.key, required this.supabaseConfigured});
  final bool supabaseConfigured;

  @override
  State<VideosPage> createState() => _VideosPageState();
}

class _VideosPageState extends State<VideosPage> {
  late Future<List<Map<String, dynamic>>> _clips;
  int _activeIndex = 0;

  @override
  void initState() {
    super.initState();
    _clips = _loadClips();
  }

  Future<List<Map<String, dynamic>>> _loadClips() async {
    if (!widget.supabaseConfigured) return [];
    final db = Supabase.instance.client;
    final rows = await db.from('video_clips')
        .select('id,title,caption,storage_path,created_at')
        .eq('review_status', 'approved')
        .eq('is_published', true)
        .order('created_at', ascending: false)
        .limit(30);
    return Future.wait(rows.map((row) async {
      final clip = Map<String, dynamic>.from(row);
      clip['stream_url'] = await db.storage.from('community-videos')
          .createSignedUrl(clip['storage_path'] as String, 3600);
      return clip;
    }));
  }

  void _refresh() => setState(() {
    _activeIndex = 0;
    _clips = _loadClips();
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _clips,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.cloud_off_rounded, size: 42),
              const SizedBox(height: 12),
              const Text('Videos could not be loaded. Check your connection and try again.'),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded), label: const Text('Retry')),
            ]),
          ));
        }
        final clips = snapshot.data ?? [];
        if (clips.isEmpty) {
          return Center(child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.video_library_outlined, size: 56,
                color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 14),
              const Text('Bakenye Clips', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Text('Short videos approved by the Bakenye moderation team will appear here. The feed is ready for community clips.',
                textAlign: TextAlign.center, style: TextStyle(height: 1.5)),
              const SizedBox(height: 14),
              OutlinedButton.icon(onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded), label: const Text('Refresh')),
            ]),
          ));
        }
        return Stack(children: [
          PageView.builder(
            scrollDirection: Axis.vertical,
            itemCount: clips.length,
            onPageChanged: (index) => setState(() => _activeIndex = index),
            itemBuilder: (context, index) => _VideoClip(
              key: ValueKey(clips[index]['id']),
              clip: clips[index],
              active: index == _activeIndex,
            ),
          ),
          Positioned(left: 16, top: 12, child: SafeArea(
            child: DecoratedBox(
              decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(18)),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Text('BAKENYE CLIPS', style: TextStyle(
                  color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 1.2)),
              ),
            ),
          )),
          Positioned(right: 12, top: 12, child: SafeArea(
            child: IconButton.filledTonal(
              tooltip: 'Refresh videos',
              onPressed: _refresh,
              icon: const Icon(Icons.refresh_rounded),
            ),
          )),
        ]);
      },
    );
  }
}

class _VideoClip extends StatefulWidget {
  const _VideoClip({super.key, required this.clip, required this.active});
  final Map<String, dynamic> clip;
  final bool active;

  @override
  State<_VideoClip> createState() => _VideoClipState();
}

class _VideoClipState extends State<_VideoClip> with WidgetsBindingObserver {
  late final VideoPlayerController _controller;
  late final Future<void> _initialization;
  bool _muted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.clip['stream_url'] as String),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _initialization = _controller.initialize().then((_) async {
      await _controller.setLooping(true);
      if (widget.active) await _controller.play();
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant _VideoClip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active && _controller.value.isInitialized) {
      if (widget.active) {
        _controller.play();
      } else {
        _controller.pause();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _controller.pause();
    else if (widget.active && _controller.value.isInitialized) _controller.play();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.clip['title']?.toString() ?? 'Bakenye community clip';
    final caption = widget.clip['caption']?.toString() ?? '';
    return Container(
      color: Colors.black,
      child: Stack(fit: StackFit.expand, children: [
        FutureBuilder<void>(
          future: _initialization,
          builder: (context, snapshot) {
            if (snapshot.hasError) return const Center(child: Icon(Icons.broken_image_outlined, color: Colors.white, size: 48));
            if (!_controller.value.isInitialized) return const Center(child: CircularProgressIndicator());
            return GestureDetector(
              onTap: () {
                if (_controller.value.isPlaying) _controller.pause();
                else _controller.play();
                setState(() {});
              },
              child: FittedBox(
                fit: BoxFit.contain,
                child: SizedBox(
                  width: _controller.value.size.width,
                  height: _controller.value.size.height,
                  child: VideoPlayer(_controller),
                ),
              ),
            );
          },
        ),
        Positioned(left: 18, right: 82, bottom: 28, child: SafeArea(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(title, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold,
              shadows: [Shadow(color: Colors.black87, blurRadius: 8)])),
            if (caption.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(caption, maxLines: 4, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, height: 1.4,
                  shadows: [Shadow(color: Colors.black87, blurRadius: 8)])),
            ],
          ]),
        )),
        Positioned(right: 14, bottom: 34, child: SafeArea(
          child: Column(children: [
            IconButton.filledTonal(
              onPressed: () {
                setState(() => _muted = !_muted);
                _controller.setVolume(_muted ? 0 : 1);
              },
              icon: Icon(_muted ? Icons.volume_off_rounded : Icons.volume_up_rounded),
              tooltip: _muted ? 'Unmute' : 'Mute',
            ),
            const SizedBox(height: 12),
            IconButton.filledTonal(
              onPressed: () {
                if (_controller.value.isPlaying) _controller.pause();
                else _controller.play();
                setState(() {});
              },
              icon: Icon(_controller.value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
              tooltip: _controller.value.isPlaying ? 'Pause' : 'Play',
            ),
          ]),
        )),
      ]),
    );
  }
}

import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';
import 'package:video_player/video_player.dart';

/// A route-owned viewer: closing the route disposes all playback resources.
class MediaViewerPage extends StatefulWidget {
  const MediaViewerPage({super.key, required this.url, required this.type,
    required this.title, this.mimeType});
  final String url;
  final String type;
  final String title;
  final String? mimeType;

  @override
  State<MediaViewerPage> createState() => _MediaViewerPageState();
}

class _MediaViewerPageState extends State<MediaViewerPage>
    with WidgetsBindingObserver {
  VideoPlayerController? _video;
  AudioPlayer? _audio;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _playing = false;
  bool _ready = false;
  bool _fullscreen = false;
  bool _failed = false;
  double _volume = 1;
  final _zoom = TransformationController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    try {
      if (widget.type == 'video') {
        final controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
        _video = controller;
        controller.addListener(_videoChanged);
        await controller.initialize();
        if (!mounted) return;
        setState(() => _ready = true);
      } else if (widget.type == 'audio') {
        final player = AudioPlayer();
        _audio = player;
        _subscriptions.add(player.onPositionChanged.listen((v) {
          if (mounted) setState(() => _position = v);
        }));
        _subscriptions.add(player.onDurationChanged.listen((v) {
          if (mounted) setState(() => _duration = v);
        }));
        _subscriptions.add(player.onPlayerStateChanged.listen((v) {
          if (mounted) setState(() => _playing = v == PlayerState.playing);
        }));
        // Prepare without autoplay.
        await player.setReleaseMode(ReleaseMode.stop);
        await player.setSource(UrlSource(widget.url));
        if (mounted) setState(() => _ready = true);
      } else if (widget.type == 'image') {
        setState(() => _ready = true);
      } else {
        setState(() => _failed = true);
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _videoChanged() {
    final v = _video?.value;
    if (!mounted || v == null) return;
    setState(() {
      _position = v.position;
      _duration = v.duration;
      _playing = v.isPlaying;
      if (v.hasError) _failed = true;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(_pause());
  }

  Future<void> _pause() async {
    try {
      if (_video?.value.isInitialized == true) await _video!.pause();
      if (_audio != null) await _audio!.pause();
    } catch (_) {}
  }

  Future<void> _toggle() async {
    try {
      if (_video != null) {
        if (_playing) { await _video!.pause(); } else { await _video!.play(); }
      } else if (_audio != null) {
        if (_playing) { await _audio!.pause(); } else { await _audio!.resume(); }
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _seek(double value) async {
    final position = Duration(milliseconds: value.round());
    try {
      if (_video != null) await _video!.seekTo(position);
      if (_audio != null) await _audio!.seek(position);
    } catch (_) {}
  }

  Future<void> _toggleFullscreen() async {
    final next = !_fullscreen;
    setState(() => _fullscreen = next);
    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
        await windowManager.setFullScreen(next);
      } else if (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        await SystemChrome.setEnabledSystemUIMode(
          next ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
        );
      }
    } catch (_) {
      if (mounted) setState(() => _fullscreen = !next);
    }
  }

  Future<void> _setVolume(double value) async {
    setState(() => _volume = value);
    try {
      if (_video != null) await _video!.setVolume(value);
      if (_audio != null) await _audio!.setVolume(value);
    } catch (_) {}
  }

  String _time(Duration d) {
    final seconds = d.inSeconds;
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_fullscreen) {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
        unawaited(windowManager.setFullScreen(false));
      } else {
        unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
      }
    }
    for (final subscription in _subscriptions) { unawaited(subscription.cancel()); }
    _video?.removeListener(_videoChanged);
    if (_video != null) unawaited(_video!.dispose());
    if (_audio != null) unawaited(_audio!.dispose());
    _zoom.dispose();
    super.dispose();
  }

  Widget _controls() {
    final max = _duration.inMilliseconds.toDouble();
    final pos = _position.inMilliseconds.toDouble().clamp(0.0, max > 0 ? max : 1.0);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Slider(value: pos, max: max > 0 ? max : 1, onChanged: max > 0 ? _seek : null),
      Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          IconButton(tooltip: _playing ? 'Pause' : 'Play', onPressed: _toggle,
            icon: Icon(_playing ? Icons.pause_circle : Icons.play_circle)),
          Text('${_time(_position)} / ${_time(_duration)}'),
          const SizedBox(width: 12),
          IconButton(tooltip: 'Mute', onPressed: () => _setVolume(_volume == 0 ? 1 : 0),
            icon: Icon(_volume == 0 ? Icons.volume_off : Icons.volume_up)),
          SizedBox(width: 110, child: Slider(value: _volume, onChanged: _setVolume)),
          if (widget.type == 'video') IconButton(tooltip: _fullscreen ? 'Exit fullscreen' : 'Fullscreen',
            onPressed: _toggleFullscreen,
            icon: Icon(_fullscreen ? Icons.fullscreen_exit : Icons.fullscreen)),
        ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final image = widget.type == 'image';
    return Scaffold(
      appBar: _fullscreen ? null : AppBar(title: Text(widget.title, overflow: TextOverflow.ellipsis),
        actions: [if (image) IconButton(tooltip: 'Fullscreen',
          onPressed: _toggleFullscreen, icon: const Icon(Icons.fullscreen))]),
      body: SafeArea(child: _failed
        ? const Center(child: Text('Media could not be opened. The format may be unsupported or the link expired.'))
        : !_ready ? const Center(child: CircularProgressIndicator())
        : Column(children: [
            if (_fullscreen) Align(alignment: Alignment.topRight, child: IconButton(
              tooltip: 'Exit fullscreen', onPressed: _toggleFullscreen,
              icon: const Icon(Icons.fullscreen_exit))),
            Expanded(child: Center(child: image
              ? InteractiveViewer(transformationController: _zoom, minScale: 1, maxScale: 5,
                  child: Image.network(widget.url, fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Text('Image unavailable.')))
              : widget.type == 'video' && _video != null
                ? AspectRatio(aspectRatio: _video!.value.aspectRatio > 0 ? _video!.value.aspectRatio : 16 / 9,
                    child: VideoPlayer(_video!))
                : const Icon(Icons.headphones, size: 72))),
            if (!image) _controls(),
            if (image) Wrap(alignment: WrapAlignment.center, children: [
              IconButton(tooltip: 'Zoom in', icon: const Icon(Icons.zoom_in),
                onPressed: () => _zoom.value = Matrix4.diagonal3Values(2, 2, 1)),
              IconButton(tooltip: 'Reset zoom', icon: const Icon(Icons.zoom_out),
                onPressed: () => _zoom.value = Matrix4.identity()),
            ]),
          ])),
    );
  }
}

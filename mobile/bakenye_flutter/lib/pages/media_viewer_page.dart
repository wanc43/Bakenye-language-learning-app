import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// A route-owned viewer: nothing plays until the user presses play.
class MediaViewerPage extends StatefulWidget {
  const MediaViewerPage({super.key, required this.url, required this.type, required this.title});
  final String url;
  final String type;
  final String title;

  @override
  State<MediaViewerPage> createState() => _MediaViewerPageState();
}

class _MediaViewerPageState extends State<MediaViewerPage> with WidgetsBindingObserver {
  VideoPlayerController? _video;
  AudioPlayer? _audio;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  Duration _position = Duration.zero, _duration = Duration.zero;
  bool _playing = false, _fullscreen = false, _ready = false;
  String? _error;
  double _volume = 1;
  bool get _isVideo => widget.type == 'video';
  bool get _isAudio => widget.type == 'audio';
  bool get _isImage => widget.type == 'image';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_isVideo) {
      final player = VideoPlayerController.networkUrl(Uri.parse(widget.url));
      _video = player;
      player.addListener(_videoChanged);
      _initVideo(player);
    } else if (_isAudio) {
      final player = AudioPlayer();
      _audio = player;
      _subscriptions.add(player.onDurationChanged.listen((v) { if (mounted) setState(() => _duration = v); }));
      _subscriptions.add(player.onPositionChanged.listen((v) { if (mounted) setState(() => _position = v); }));
      _subscriptions.add(player.onPlayerStateChanged.listen((v) { if (mounted) setState(() => _playing = v == PlayerState.playing); }));
      _subscriptions.add(player.onPlayerComplete.listen((_) { if (mounted) setState(() { _playing = false; _position = Duration.zero; }); }));
      _initAudio(player);
    }
  }

  Future<void> _initVideo(VideoPlayerController player) async {
    try {
      await player.initialize();
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _error = 'This video format or source could not be opened.');
    }
  }

  Future<void> _initAudio(AudioPlayer player) async {
    try {
      await player.setSourceUrl(widget.url);
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _error = 'This audio format or source could not be opened.');
    }
  }

  void _videoChanged() {
    final v = _video?.value;
    if (!mounted || v == null) return;
    setState(() {
      _position = v.position;
      _duration = v.duration;
      _playing = v.isPlaying;
      if (v.hasError) _error = 'Video playback failed. Try another supported format.';
    });
  }

  Future<void> _pause() async {
    if (_video?.value.isInitialized == true) await _video!.pause();
    if (_audio != null) await _audio!.pause();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(_pause());
  }

  Future<void> _toggle() async {
    try {
      if (_playing) { await _pause(); return; }
      if (_isVideo) {
        if (_video!.value.position >= _video!.value.duration) await _video!.seekTo(Duration.zero);
        await _video!.play();
      } else if (_isAudio) {
        await _audio!.resume();
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Playback failed. Check the file format or connection.');
    }
  }

  Future<void> _seek(double value) async {
    final position = Duration(milliseconds: value.round());
    if (_isVideo) await _video!.seekTo(position);
    if (_isAudio) await _audio!.seek(position);
  }

  Future<void> _setVolume(double value) async {
    setState(() => _volume = value);
    if (_isVideo) await _video!.setVolume(value);
    if (_isAudio) await _audio!.setVolume(value);
  }

  String _time(Duration d) {
    final s = d.inSeconds;
    final m = s ~/ 60;
    return (m >= 60 ? '${m ~/ 60}:' : '') + (m % 60).toString().padLeft(2, '0') + ':' + (s % 60).toString().padLeft(2, '0');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _video?.removeListener(_videoChanged);
    _video?.dispose();
    for (final sub in _subscriptions) { sub.cancel(); }
    _audio?.dispose();
    super.dispose();
  }

  Widget _controls() {
    final max = _duration.inMilliseconds.toDouble();
    final position = _position.inMilliseconds.toDouble().clamp(0.0, max > 0 ? max : 1.0).toDouble();
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Slider(value: position, max: max > 0 ? max : 1, onChanged: max > 0 ? _seek : null),
      Wrap(crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.center, children: [
        IconButton(tooltip: _playing ? 'Pause' : 'Play', onPressed: _toggle, icon: Icon(_playing ? Icons.pause : Icons.play_arrow)),
        Text('${_time(_position)} / ${_time(_duration)}'),
        const SizedBox(width: 8),
        const Icon(Icons.volume_up),
        SizedBox(width: 110, child: Slider(value: _volume, onChanged: _setVolume)),
        if (_isVideo || _isImage) IconButton(tooltip: _fullscreen ? 'Exit fullscreen' : 'Fullscreen',
          onPressed: () => setState(() => _fullscreen = !_fullscreen),
          icon: Icon(_fullscreen ? Icons.fullscreen_exit : Icons.fullscreen)),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (didPop, result) { if (didPop) unawaited(_pause()); },
      child: Scaffold(
        appBar: _fullscreen ? null : AppBar(title: Text(widget.title, overflow: TextOverflow.ellipsis), actions: [
          if (_isImage) IconButton(tooltip: 'Fullscreen', onPressed: () => setState(() => _fullscreen = true), icon: const Icon(Icons.fullscreen)),
        ]),
        body: SafeArea(child: _isImage
          ? Stack(children: [Positioned.fill(child: LayoutBuilder(builder: (context, constraints) => InteractiveViewer(
              minScale: 1, maxScale: 5,
              child: SizedBox(width: constraints.maxWidth, height: constraints.maxHeight,
                child: Image.network(widget.url, fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const Center(child: Text('Image could not be opened.'))))))),
              if (_fullscreen) Align(alignment: Alignment.topRight, child: IconButton(tooltip: 'Exit fullscreen', onPressed: () => setState(() => _fullscreen = false), icon: const Icon(Icons.fullscreen_exit))),
            ])
          : !_isVideo && !_isAudio
            ? const Center(child: Text('Unsupported media format.'))
            : _error != null ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!)))
            : !_ready ? const Center(child: CircularProgressIndicator())
            : Column(children: [
                Expanded(child: Center(child: _isVideo
                  ? AspectRatio(aspectRatio: _video!.value.aspectRatio > 0 ? _video!.value.aspectRatio : 16 / 9, child: VideoPlayer(_video!))
                  : const Icon(Icons.audio_file_outlined, size: 80))),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: _controls()),
              ])),
      ),
    );
  }
}

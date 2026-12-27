import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';
import 'package:file_picker/file_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

class VideosPage extends StatefulWidget {
  const VideosPage({super.key, required this.supabaseConfigured, this.isActive = true});
  final bool supabaseConfigured;
  final bool isActive;

  @override
  State<VideosPage> createState() => _VideosPageState();
}

class _VideosPageState extends State<VideosPage> {
  late Future<List<Map<String, dynamic>>> _clips;
  late Future<List<Map<String, dynamic>>> _myClips;
  int _activeIndex = 0;

  @override
  void initState() {
    super.initState();
    _clips = _loadClips();
    _myClips = _loadMyClips();
  }

  @override
  void didUpdateWidget(covariant VideosPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.supabaseConfigured && widget.supabaseConfigured) {
      _refresh();
    }
  }

  Future<List<Map<String, dynamic>>> _loadMyClips() async {
    if (!widget.supabaseConfigured) return [];
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return [];
    final rows = await Supabase.instance.client
        .from('video_clips')
        .select('id,title,caption,collection_key,review_status,is_published,created_at')
        .eq('created_by', user.id)
        .order('created_at', ascending: false)
        .limit(30);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList(growable: false);
  }

  Future<void> _showMySubmissions() async {
    setState(() => _myClips = _loadMyClips());
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.72,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('My video submissions',
                    style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                const Text('Track the moderation status of clips you have uploaded.'),
                const SizedBox(height: 14),
                Expanded(
                  child: FutureBuilder<List<Map<String, dynamic>>>(
                    future: _myClips,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.hasError) {
                        return const Center(child: Text('Your submissions could not be loaded.'));
                      }
                      final submissions = snapshot.data ?? [];
                      if (submissions.isEmpty) {
                        return const Center(child: Text('You have not submitted any videos yet.'));
                      }
                      return ListView.separated(
                        itemCount: submissions.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final clip = submissions[index];
                          final status = clip['review_status'] as String? ?? 'pending';
                          final label = switch (status) {
                            'approved' => 'Approved',
                            'rejected' => 'Not approved',
                            'in_review' => 'Under review',
                            _ => 'Waiting approval',
                          };
                          final color = switch (status) {
                            'approved' => Colors.green,
                            'rejected' => Colors.redAccent,
                            _ => const Color(0xFFB7791F),
                          };
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const CircleAvatar(child: Icon(Icons.video_file_outlined)),
                            title: Text(clip['title']?.toString() ?? 'Community video'),
                            subtitle: Text(label),
                            trailing: Icon(Icons.circle, size: 11, color: color),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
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
    return rows.map((row) => Map<String, dynamic>.from(row)).toList(growable: false);
  }

  Future<void> _submitClip() async {
    final user = widget.supabaseConfigured ? Supabase.instance.client.auth.currentUser : null;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sign in to submit a video for review.')));
      return;
    }
    final title = TextEditingController();
    final caption = TextEditingController();
    List<PlatformFile> selectedFiles = [];
    String? collectionKey;
    bool permissionConfirmed = false;
    final accepted = await showDialog<bool>(context: context, builder: (dialogContext) =>
      StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
        title: const Text('Submit community clips'),
        content: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: title, maxLength: 120, onChanged: (_) => setDialogState(() {}),
            decoration: const InputDecoration(labelText: 'Submission title')),
          TextField(controller: caption, maxLength: 1200, maxLines: 3,
            decoration: const InputDecoration(labelText: 'Caption (optional)')),
          DropdownButtonFormField<String>(
            value: collectionKey,
            decoration: const InputDecoration(labelText: 'Choose video collection'),
            items: const [
              DropdownMenuItem(value: 'history', child: Text('History & origins')),
              DropdownMenuItem(value: 'traditions', child: Text('Traditions & practices')),
              DropdownMenuItem(value: 'language', child: Text('Lukenye language')),
              DropdownMenuItem(value: 'music', child: Text('Music & songs')),
              DropdownMenuItem(value: 'events', child: Text('Events & gatherings')),
              DropdownMenuItem(value: 'community_stories', child: Text('Community stories')),
            ],
            onChanged: (value) => setDialogState(() => collectionKey = value),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              final files = await FilePicker.pickFiles(type: FileType.video, allowMultiple: true);
              if (files.isEmpty) return;
              if (files.length > 5) {
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Choose no more than 5 videos per submission.')));
                return;
              }
              for (final file in files) {
                final ext = (file.extension ?? '').toLowerCase();
                final size = file.lengthSync() ?? await file.length();
                if (!['mp4','webm','mov'].contains(ext) || size == 0 || size > 6 * 1024 * 1024) {
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('${file.name} must be MP4, WebM or MOV and no larger than 6 MB.')));
                  return;
                }
              }
              setDialogState(() => selectedFiles = files);
            },
            icon: const Icon(Icons.video_file_outlined),
            label: Text(selectedFiles.isEmpty ? 'Choose videos · up to 5 (6 MB each)' : '${selectedFiles.length} video(s) selected'),
          ),
          if (selectedFiles.isNotEmpty)
            Align(alignment: Alignment.centerLeft, child: Text(
              selectedFiles.map((file) => file.name).join('\n'),
              style: Theme.of(context).textTheme.bodySmall,
            )),
          const SizedBox(height: 8),
          const Text('Clips stay private until approved. Do not show addresses, phone numbers, school details or private information without permission. If you are under 18, involve a trusted adult before uploading.',
            style: TextStyle(fontSize: 12, height: 1.4)),
          CheckboxListTile(contentPadding: EdgeInsets.zero, value: permissionConfirmed,
            onChanged: (value) => setDialogState(() => permissionConfirmed = value ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('I have permission to share these clips and confirm they respect other people’s privacy.')),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: title.text.trim().length < 3 || selectedFiles.isEmpty ||
              collectionKey == null || !permissionConfirmed
            ? null : () => Navigator.pop(dialogContext, true), child: const Text('Submit for review')),
        ],
      )));
    if (accepted != true) {
      title.dispose();
      caption.dispose();
      return;
    }
    final uploadedPaths = <String>[];
    try {
      final db = Supabase.instance.client;
      final rows = <Map<String, dynamic>>[];
      for (var index = 0; index < selectedFiles.length; index++) {
        final file = selectedFiles[index];
        final ext = (file.extension ?? 'mp4').toLowerCase();
        final bytes = await file.readAsBytes();
        if (bytes.isEmpty || bytes.length > 6 * 1024 * 1024) {
          throw StateError('Each video must be non-empty and no larger than 6 MB.');
        }
        final path = '${user.id}/${DateTime.now().microsecondsSinceEpoch}_${index}.$ext';
        await db.storage.from('community-videos').uploadBinary(path, bytes,
          fileOptions: FileOptions(contentType: switch (ext) {
            'webm' => 'video/webm', 'mov' => 'video/quicktime', _ => 'video/mp4',
          }, upsert: false));
        uploadedPaths.add(path);
        rows.add({
          'title': selectedFiles.length == 1 ? title.text.trim() : '${title.text.trim()} · ${file.name}',
          'caption': caption.text.trim(),
          'collection_key': collectionKey,
          'storage_path': path,
          'created_by': user.id,
          'review_status': 'pending',
          'is_published': false,
          'permission_confirmed': true,
        });
      }
      await db.from('video_clips').insert(rows);
      if (mounted) {
        setState(() => _myClips = _loadMyClips());
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${rows.length} clip(s) submitted. They remain private until approved.')));
      }
    } catch (_) {
      if (uploadedPaths.isNotEmpty) {
        try { await Supabase.instance.client.storage.from('community-videos').remove(uploadedPaths); } catch (_) {}
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Video upload failed. Check your connection and try again.')));
    } finally {
      title.dispose();
      caption.dispose();
    }
  }
  void _refresh() => setState(() {
    _activeIndex = 0;
    _clips = _loadClips();
    _myClips = _loadMyClips();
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
              if (widget.supabaseConfigured && Supabase.instance.client.auth.currentUser != null) ...[
                FilledButton.icon(onPressed: _submitClip,
                  icon: const Icon(Icons.video_call_outlined), label: const Text('Submit a clip')),
                TextButton.icon(onPressed: _showMySubmissions,
                  icon: const Icon(Icons.video_library_outlined), label: const Text('My submissions & approval status')),
              ],
              const SizedBox(height: 8),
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
              active: widget.isActive && index == _activeIndex,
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
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (widget.supabaseConfigured && Supabase.instance.client.auth.currentUser != null) ...[
                IconButton.filledTonal(tooltip: 'Submit a clip', onPressed: _submitClip,
                  icon: const Icon(Icons.video_call_outlined)),
                IconButton.filledTonal(tooltip: 'My submissions and approval status',
                  onPressed: _showMySubmissions,
                  icon: const Icon(Icons.video_library_outlined)),
              ],
              IconButton.filledTonal(tooltip: 'Refresh videos', onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded)),
            ]),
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
  VideoPlayerController? _controller;
  Future<void>? _initialization;
  bool _muted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.active) _initialization = _preparePlayer();
  }

  Future<void> _preparePlayer() async {
    final signedUrl = await Supabase.instance.client.storage.from('community-videos')
        .createSignedUrl(widget.clip['storage_path'] as String, 3600);
    if (!mounted || !widget.active) return;
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(signedUrl),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _controller = controller;
    await controller.initialize();
    await controller.setLooping(true);
    // Deliberately do not autoplay. Playback starts only after an explicit tap.
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant _VideoClip oldWidget) {
    super.didUpdateWidget(oldWidget);
    final controller = _controller;
    if (oldWidget.active != widget.active) {
      if (widget.active) {
        if (controller == null) {
          // Prepare only the visible clip; playback still requires an explicit tap.
          _initialization = _preparePlayer();
        }
      } else {
        controller?.pause();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (state != AppLifecycleState.resumed) controller?.pause();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.clip['title']?.toString() ?? 'Bakenye community clip';
    final caption = widget.clip['caption']?.toString() ?? '';
    final controller = _controller;
    return Container(
      color: Colors.black,
      child: Stack(fit: StackFit.expand, children: [
        FutureBuilder<void>(
          future: _initialization,
          builder: (context, snapshot) {
            if (_initialization == null) {
              return const Center(
                child: Icon(Icons.play_circle_outline_rounded,
                    color: Colors.white54, size: 48),
              );
            }
            if (snapshot.hasError) return const Center(child: Icon(Icons.broken_image_outlined, color: Colors.white, size: 48));
            if (controller == null || !controller.value.isInitialized) {
              return const Center(child: CircularProgressIndicator());
            }
            return GestureDetector(
              onTap: () {
                if (controller.value.isPlaying) controller.pause();
                else controller.play();
                setState(() {});
              },
              child: FittedBox(
                fit: BoxFit.contain,
                child: SizedBox(
                  width: controller.value.size.width,
                  height: controller.value.size.height,
                  child: VideoPlayer(controller),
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
        if (controller?.value.isInitialized == true)
          Positioned(left: 16, right: 16, bottom: 12, child: SafeArea(
            child: VideoProgressIndicator(
              controller!,
              allowScrubbing: true,
              padding: const EdgeInsets.symmetric(vertical: 8),
              colors: const VideoProgressColors(
                playedColor: Colors.white,
                bufferedColor: Colors.white54,
                backgroundColor: Colors.white24,
              ),
            ),
          )),
        Positioned(right: 14, bottom: 34, child: SafeArea(
          child: Column(children: [
            IconButton.filledTonal(
              onPressed: controller == null ? null : () {
                setState(() => _muted = !_muted);
                controller.setVolume(_muted ? 0 : 1);
              },
              icon: Icon(_muted ? Icons.volume_off_rounded : Icons.volume_up_rounded),
              tooltip: _muted ? 'Unmute' : 'Mute',
            ),
            const SizedBox(height: 12),
            IconButton.filledTonal(
              onPressed: controller == null ? null : () {
                if (controller.value.isPlaying) controller.pause();
                else controller.play();
                setState(() {});
              },
              icon: Icon(controller?.value.isPlaying == true ? Icons.pause_rounded : Icons.play_arrow_rounded),
              tooltip: controller?.value.isPlaying == true ? 'Pause' : 'Play',
            ),
            const SizedBox(height: 12),
            IconButton.filledTonal(
              tooltip: 'Open fullscreen player',
              onPressed: controller == null || !controller.value.isInitialized
                  ? null
                  : () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => _FullscreenVideoPage(controller: controller),
                      )),
              icon: const Icon(Icons.fullscreen_rounded),
            ),
          ]),
        )),
      ]),
    );
  }
}


class _FullscreenVideoPage extends StatefulWidget {
  const _FullscreenVideoPage({required this.controller});

  final VideoPlayerController controller;

  @override
  State<_FullscreenVideoPage> createState() => _FullscreenVideoPageState();
}

class _FullscreenVideoPageState extends State<_FullscreenVideoPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _enterFullscreen());
  }

  Future<void> _enterFullscreen() async {
    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
        await windowManager.setFullScreen(true);
      } else if (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      }
    } catch (_) {}
  }

  Future<void> _exitFullscreen() async {
    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
        await windowManager.setFullScreen(false);
      } else {
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    unawaited(_exitFullscreen());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      title: const Text('Bakenye video'),
    ),
    body: SafeArea(
      child: ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: widget.controller,
        builder: (context, value, _) => LayoutBuilder(
          builder: (context, constraints) {
            final ratio = value.aspectRatio > 0 ? value.aspectRatio : 16 / 9;
            final controlsHeight = 150.0;
            final availableHeight = (constraints.maxHeight - controlsHeight)
                .clamp(80.0, constraints.maxHeight)
                .toDouble();
            final videoWidth = constraints.maxWidth < availableHeight * ratio
                ? constraints.maxWidth
                : availableHeight * ratio;
            final videoHeight = videoWidth / ratio;
            return Column(
              children: [
                Expanded(
                  child: Center(
                    child: value.isInitialized
                        ? SizedBox(
                            width: videoWidth,
                            height: videoHeight,
                            child: VideoPlayer(widget.controller),
                          )
                        : const CircularProgressIndicator(),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: VideoProgressIndicator(
                    widget.controller,
                    allowScrubbing: true,
                    colors: const VideoProgressColors(
                      playedColor: Colors.white,
                      bufferedColor: Colors.white54,
                      backgroundColor: Colors.white24,
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      color: Colors.white,
                      tooltip: 'Back 10 seconds',
                      onPressed: () {
                        final target = value.position - const Duration(seconds: 10);
                        widget.controller.seekTo(target < Duration.zero ? Duration.zero : target);
                      },
                      icon: const Icon(Icons.replay_10_rounded),
                    ),
                    IconButton(
                      color: Colors.white,
                      tooltip: value.isPlaying ? 'Pause' : 'Play',
                      onPressed: () => value.isPlaying
                          ? widget.controller.pause()
                          : widget.controller.play(),
                      icon: Icon(
                        value.isPlaying
                            ? Icons.pause_circle_filled_rounded
                            : Icons.play_circle_fill_rounded,
                        size: 42,
                      ),
                    ),
                    IconButton(
                      color: Colors.white,
                      tooltip: 'Forward 10 seconds',
                      onPressed: () {
                        final target = value.position + const Duration(seconds: 10);
                        widget.controller.seekTo(
                          target > value.duration ? value.duration : target,
                        );
                      },
                      icon: const Icon(Icons.forward_10_rounded),
                    ),
                    IconButton(
                      color: Colors.white,
                      tooltip: value.volume == 0 ? 'Unmute' : 'Mute',
                      onPressed: () => widget.controller.setVolume(value.volume == 0 ? 1 : 0),
                      icon: Icon(
                        value.volume == 0
                            ? Icons.volume_off_rounded
                            : Icons.volume_up_rounded,
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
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
        .select('id,title,caption,review_status,is_published,created_at')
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
    PlatformFile? selectedFile;
    bool permissionConfirmed = false;
    final accepted = await showDialog<bool>(context: context, builder: (dialogContext) =>
      StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
        title: const Text('Submit a community clip'),
        content: SizedBox(width: 440, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: title, maxLength: 120, onChanged: (_) => setDialogState(() {}), decoration: const InputDecoration(labelText: 'Clip title')),
          TextField(controller: caption, maxLength: 1200, maxLines: 3, decoration: const InputDecoration(labelText: 'Caption (optional)')),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              final file = await FilePicker.pickFile(type: FileType.video);
              if (file == null) return;
              final ext = (file.extension ?? '').toLowerCase();
              final size = file.lengthSync() ?? await file.length();
              if (!['mp4','webm','mov'].contains(ext) || size > 6 * 1024 * 1024) {
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Choose an MP4, WebM or MOV video up to 6 MB.')));
                return;
              }
              setDialogState(() => selectedFile = file);
            },
            icon: const Icon(Icons.video_file_outlined),
            label: Text(selectedFile?.name ?? 'Choose video · 6 MB max'),
          ),
          const SizedBox(height: 8),
          const Text('Clips stay private until approved. Do not show addresses, phone numbers, school details or private information without permission. If you are under 18, involve a trusted adult before uploading.',
            style: TextStyle(fontSize: 12, height: 1.4)),
          CheckboxListTile(contentPadding: EdgeInsets.zero, value: permissionConfirmed,
            onChanged: (value) => setDialogState(() => permissionConfirmed = value ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('I have permission to share this clip and confirm it respects other people’s privacy.')),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: title.text.trim().length < 3 || selectedFile == null || !permissionConfirmed
            ? null : () => Navigator.pop(dialogContext, true), child: const Text('Submit for review')),
        ],
      )));
    if (accepted != true || selectedFile == null) {
      title.dispose(); caption.dispose(); return;
    }
    try {
      final db = Supabase.instance.client;
      final file = selectedFile!;
      final ext = (file.extension ?? 'mp4').toLowerCase();
      final path = '${user.id}/${DateTime.now().microsecondsSinceEpoch}.$ext';
      final bytes = await file.readAsBytes();
      await db.storage.from('community-videos').uploadBinary(path, bytes,
        fileOptions: FileOptions(contentType: switch (ext) {
          'webm' => 'video/webm', 'mov' => 'video/quicktime', _ => 'video/mp4',
        }, upsert: false));
      try {
        await db.from('video_clips').insert({
          'title': title.text.trim(), 'caption': caption.text.trim(),
          'storage_path': path, 'created_by': user.id,
          'review_status': 'pending', 'is_published': false,
          'permission_confirmed': true,
        });
      } catch (_) {
        await db.storage.from('community-videos').remove([path]);
        rethrow;
      }
      if (mounted) {
        setState(() => _myClips = _loadMyClips());
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Clip submitted. Its status is available under My submissions.')));
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Video upload failed. Check your connection and try again.')));
    } finally {
      title.dispose(); caption.dispose();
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
    if (!mounted) return;
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(signedUrl),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _controller = controller;
    await controller.initialize();
    await controller.setLooping(true);
    if (widget.active) await controller.play();
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant _VideoClip oldWidget) {
    super.didUpdateWidget(oldWidget);
    final controller = _controller;
    if (oldWidget.active != widget.active) {
      if (widget.active) {
        if (controller?.value.isInitialized == true) {
          controller!.play();
        } else {
          // Only initialize the visible clip. Adjacent PageView items stay idle.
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
    else if (widget.active && controller?.value.isInitialized == true) controller!.play();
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
          ]),
        )),
      ]),
    );
  }
}

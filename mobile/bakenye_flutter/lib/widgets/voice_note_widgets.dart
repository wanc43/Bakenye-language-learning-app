import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const Duration voiceNoteMaximumDuration = Duration(minutes: 2);

String formatVoiceDuration(Duration duration) {
  final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

/// Records a short voice note, lets the sender preview or discard it, then
/// uploads it to the private Supabase voice-notes bucket.
class VoiceNoteComposer extends StatefulWidget {
  const VoiceNoteComposer({
    super.key,
    required this.onUploaded,
    this.bucket = 'voice-notes',
    this.maxDuration = voiceNoteMaximumDuration,
    this.onUploadingChanged,
  });

  final Future<void> Function(String storagePath, int durationMs) onUploaded;
  final String bucket;
  final Duration maxDuration;
  final ValueChanged<bool>? onUploadingChanged;

  @override
  State<VoiceNoteComposer> createState() => _VoiceNoteComposerState();
}

class _VoiceNoteComposerState extends State<VoiceNoteComposer> {
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _previewPlayer = AudioPlayer();
  Timer? _ticker;
  StreamSubscription<void>? _previewCompleteSubscription;
  String? _recordingPath;
  Duration _elapsed = Duration.zero;
  DateTime? _recordingStartedAt;
  bool _recording = false;
  bool _previewing = false;
  bool _uploading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _previewCompleteSubscription = _previewPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _previewing = false);
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _previewCompleteSubscription?.cancel();
    _recorder.dispose();
    _previewPlayer.dispose();
    final path = _recordingPath;
    if (path != null) {
      File(path).delete().catchError((_) => File(path));
    }
    super.dispose();
  }

  Future<void> _startRecording() async {
    setState(() => _error = null);
    try {
      if (!Platform.isWindows && !(await _recorder.hasPermission())) {
        setState(() => _error = 'Microphone permission is required to record.');
        return;
      }
      final directory = await getTemporaryDirectory();
      final extension = Platform.isWindows ? 'wav' : 'm4a';
      final path = '${directory.path}${Platform.pathSeparator}bakenye_voice_${DateTime.now().microsecondsSinceEpoch}.$extension';
      await _recorder.start(
        RecordConfig(
          encoder: Platform.isWindows ? AudioEncoder.wav : AudioEncoder.aacLc,
          bitRate: 64000,
          sampleRate: 44100,
          numChannels: 1,
        ),
        path: path,
      );
      if (!mounted) return;
      setState(() {
        _recordingPath = path;
        _elapsed = Duration.zero;
        _recordingStartedAt = DateTime.now();
        _recording = true;
      });
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || !_recording) return;
        setState(() => _elapsed = DateTime.now().difference(_recordingStartedAt ?? DateTime.now()));
        if (_elapsed >= widget.maxDuration) {
          _stopRecording();
        }
      });
    } catch (_) {
      if (mounted) setState(() => _error = Platform.isWindows
          ? 'Recording failed. Enable microphone access for desktop apps in Windows Privacy settings.'
          : 'Could not start recording. Check microphone permission in app settings.');
    }
  }

  Future<void> _stopRecording() async {
    _ticker?.cancel();
    final startedAt = _recordingStartedAt;
    final elapsed = startedAt == null ? _elapsed : DateTime.now().difference(startedAt);
    _elapsed = elapsed > widget.maxDuration ? widget.maxDuration : elapsed;
    try {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() {
        _recording = false;
        _recordingPath = path ?? _recordingPath;
      });
    } catch (_) {
      if (mounted) setState(() {
        _recording = false;
        _error = 'Recording could not be saved.';
      });
    }
  }

  Future<void> _cancelRecording() async {
    _ticker?.cancel();
    try {
      if (_recording) await _recorder.cancel();
      await _previewPlayer.stop();
      final path = _recordingPath;
      if (path != null) await File(path).delete().catchError((_) => File(path));
    } catch (_) {
      // The local recording is disposable; continue resetting the composer.
    }
    if (mounted) setState(() {
      _recording = false;
      _previewing = false;
      _recordingPath = null;
      _elapsed = Duration.zero;
      _recordingStartedAt = null;
      _error = null;
    });
  }

  Future<void> _togglePreview() async {
    final path = _recordingPath;
    if (path == null) return;
    try {
      if (_previewing) {
        await _previewPlayer.pause();
      } else {
        await _previewPlayer.play(DeviceFileSource(path));
      }
      if (mounted) setState(() => _previewing = !_previewing);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not preview this recording.');
    }
  }

  Future<void> _upload() async {
    final path = _recordingPath;
    final user = Supabase.instance.client.auth.currentUser;
    if (path == null || user == null || _uploading) return;
    setState(() { _uploading = true; _error = null; });
    widget.onUploadingChanged?.call(true);
    String? uploadedStoragePath;
    var attachedToContent = false;
    try {
      final extension = path.split('.').last.toLowerCase();
      final storagePath = '${user.id}/${DateTime.now().microsecondsSinceEpoch}.$extension';
      final bytes = await File(path).readAsBytes();
      if (bytes.isEmpty) throw StateError('Empty voice note');
      uploadedStoragePath = storagePath;
      await Supabase.instance.client.storage.from(widget.bucket).uploadBinary(
        storagePath,
        bytes,
        fileOptions: FileOptions(
          contentType: extension == 'wav' ? 'audio/wav' : 'audio/mp4',
          upsert: false,
        ),
      );
      final durationMs = _elapsed.inMilliseconds.clamp(1, widget.maxDuration.inMilliseconds).toInt();
      await widget.onUploaded(storagePath, durationMs);
      attachedToContent = true;
      try { await _previewPlayer.stop(); } catch (_) {}
      await File(path).delete().catchError((_) => File(path));
      if (mounted) setState(() {
        _recordingPath = null;
        _elapsed = Duration.zero;
        _recordingStartedAt = null;
        _previewing = false;
      });
    } catch (_) {
      if (!attachedToContent && uploadedStoragePath != null) {
        try { await Supabase.instance.client.storage.from(widget.bucket).remove([uploadedStoragePath]); } catch (_) {}
      }
      if (mounted) setState(() => _error = 'Upload failed. Your recording is still available to retry.');
    } finally {
      if (mounted) setState(() => _uploading = false);
      widget.onUploadingChanged?.call(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasPreview = !_recording && _recordingPath != null;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (_recording)
                  IconButton(
                    tooltip: 'Stop recording',
                    onPressed: _stopRecording,
                    icon: const Icon(Icons.stop_circle_outlined),
                  )
                else if (hasPreview)
                  IconButton(
                    tooltip: _previewing ? 'Pause preview' : 'Preview recording',
                    onPressed: _togglePreview,
                    icon: Icon(_previewing ? Icons.pause_circle_outline : Icons.play_circle_outline),
                  )
                else
                  IconButton(
                    tooltip: 'Start voice recording',
                    onPressed: _uploading ? null : _startRecording,
                    icon: const Icon(Icons.mic_none_rounded),
                  ),
                Expanded(
                  child: Text(
                    _recording
                        ? 'Recording · ${formatVoiceDuration(_elapsed)} / ${formatVoiceDuration(widget.maxDuration)}'
                        : hasPreview
                            ? 'Preview · ${formatVoiceDuration(_elapsed)}'
                            : 'Record a voice note (up to 2 minutes)',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                if (_recording || hasPreview)
                  IconButton(
                    tooltip: 'Cancel recording',
                    onPressed: _uploading ? null : _cancelRecording,
                    icon: const Icon(Icons.delete_outline),
                  ),
                if (hasPreview)
                  FilledButton.tonalIcon(
                    onPressed: _uploading ? null : _upload,
                    icon: _uploading
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.cloud_upload_outlined),
                    label: Text(_uploading ? 'Uploading' : 'Send'),
                  ),
              ],
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(left: 8, top: 4),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ],
        ),
      ),
    );
  }
}

/// Plays a voice note stored in the private Supabase bucket using a short-lived
/// signed URL. The widget never exposes a permanent public media URL.
class VoiceNotePlayer extends StatefulWidget {
  const VoiceNotePlayer({
    super.key,
    required this.storagePath,
    required this.durationMs,
    this.bucket = 'voice-notes',
  });

  final String storagePath;
  final int durationMs;
  final String bucket;

  @override
  State<VoiceNotePlayer> createState() => _VoiceNotePlayerState();
}

class _VoiceNotePlayerState extends State<VoiceNotePlayer> {
  late final AudioPlayer _player;
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<void>? _completeSubscription;
  Duration _position = Duration.zero;
  Duration? _total;
  bool _loading = false;
  bool _playing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _player = AudioPlayer();
    _positionSubscription = _player.onPositionChanged.listen((value) {
      if (mounted) setState(() => _position = value);
    });
    _completeSubscription = _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() { _playing = false; _position = Duration.zero; });
    });
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _completeSubscription?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_loading) return;
    setState(() { _loading = true; _error = null; });
    try {
      if (_playing) {
        await _player.pause();
        if (mounted) setState(() => _playing = false);
      } else {
        final duration = Duration(milliseconds: widget.durationMs);
        _total = duration;
        if (_position == Duration.zero) {
          final url = await Supabase.instance.client.storage
              .from(widget.bucket).createSignedUrl(widget.storagePath, 3600);
          await _player.play(UrlSource(url));
        } else {
          await _player.resume();
        }
        if (mounted) setState(() => _playing = true);
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Audio is unavailable or you do not have access.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _total ?? Duration(milliseconds: widget.durationMs);
    final maxMs = total.inMilliseconds > 0 ? total.inMilliseconds : 1;
    final value = _position.inMilliseconds.clamp(0, maxMs).toDouble();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: _playing ? 'Pause voice note' : 'Play voice note',
          onPressed: _toggle,
          icon: _loading
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(_playing ? Icons.pause_circle_filled : Icons.play_circle_fill),
        ),
        SizedBox(
          width: 132,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Slider(
                value: value,
                min: 0,
                max: maxMs.toDouble(),
                onChanged: _total == null ? null : (next) async {
                  final position = Duration(milliseconds: next.round());
                  await _player.seek(position);
                  if (mounted) setState(() => _position = position);
                },
              ),
              Text(
                '${formatVoiceDuration(_position)} / ${formatVoiceDuration(total)}',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ),
        if (_error != null)
          Tooltip(message: _error!, child: const Icon(Icons.error_outline, size: 18)),
      ],
    );
  }
}

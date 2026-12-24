import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminVocabularyPage extends StatefulWidget {
  const AdminVocabularyPage({super.key});

  @override
  State<AdminVocabularyPage> createState() => _AdminVocabularyPageState();
}

class _AdminVocabularyPageState extends State<AdminVocabularyPage> {
  SupabaseClient get db => Supabase.instance.client;
  late Future<_VocabularyAdminData> _data = _load();

  Future<_VocabularyAdminData> _load() async {
    final user = db.auth.currentUser;
    if (user == null) return const _VocabularyAdminData(allowed: false);
    final profile = await db.from('profiles').select('role,status')
        .eq('id', user.id).maybeSingle();
    final allowed = profile != null &&
        ['admin', 'super_admin', 'historian'].contains(profile['role']) &&
        profile['status'] == 'active';
    if (!allowed) return const _VocabularyAdminData(allowed: false);
    final rows = await db.from('learning_pronunciation_entries')
        .select('id,lukenye_text,english_gloss,pronunciation_guide,audio_url,sample_sentence,speaker_name,dialect_note,review_status,is_demo,sort_order,storage_path')
        .order('sort_order');
    return _VocabularyAdminData(
      allowed: true,
      entries: rows.map((row) => Map<String, dynamic>.from(row)).toList(),
    );
  }

  void _refresh() {
    if (mounted) setState(() => _data = _load());
  }

  void _notice(String message) {
    if (mounted) ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _entrySubtitle(Map<String, dynamic> entry) {
    final gloss = entry['english_gloss']?.toString() ?? '';
    final speaker = entry['speaker_name']?.toString() ?? 'Not supplied';
    final status = entry['review_status']?.toString() ?? 'pending';
    final audio = entry['audio_url'] == null ? 'No audio' : 'Audio linked';
    final storagePath = entry['storage_path']?.toString();
    final pathLabel = storagePath == null || storagePath.isEmpty
        ? ''
        : '\nStorage path: $storagePath';
    return '$gloss\nSpeaker: $speaker · $status · $audio$pathLabel';
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Required' : null;

  String? _audioUrlValidator(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final uri = Uri.tryParse(text);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      return 'Use a valid HTTPS recording URL';
    }
    return null;
  }

  Future<void> _editEntry({Map<String, dynamic>? entry}) async {
    final lukenye = TextEditingController(text: entry?['lukenye_text']?.toString() ?? '');
    final gloss = TextEditingController(text: entry?['english_gloss']?.toString() ?? '');
    final guide = TextEditingController(text: entry?['pronunciation_guide']?.toString() ?? '');
    final audio = TextEditingController(text: entry?['audio_url']?.toString() ?? '');
    final sentence = TextEditingController(text: entry?['sample_sentence']?.toString() ?? '');
    final speaker = TextEditingController(text: entry?['speaker_name']?.toString() ?? '');
    final dialect = TextEditingController(text: entry?['dialect_note']?.toString() ?? '');
    final form = GlobalKey<FormState>();
    PlatformFile? selectedAudio;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (dialogContext, setDialogState) => AlertDialog(
        title: Text(entry == null ? 'Add vocabulary entry' : 'Edit vocabulary entry'),
        content: SizedBox(
          width: 480,
          child: Form(
            key: form,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextFormField(controller: lukenye, decoration: const InputDecoration(labelText: 'Lukenye word or phrase'), validator: _required),
                TextFormField(controller: gloss, decoration: const InputDecoration(labelText: 'English meaning'), validator: _required),
                TextFormField(controller: guide, decoration: const InputDecoration(labelText: 'Pronunciation guide'), maxLines: 2),
                TextFormField(controller: audio, onChanged: (_) => setDialogState(() => selectedAudio = null), decoration: const InputDecoration(labelText: 'HTTPS audio recording URL', helperText: 'Use a stable link to a recording shared with the speaker’s permission.'), validator: _audioUrlValidator),
                TextButton.icon(
                  onPressed: () async {
                    final files = await FilePicker.pickFiles(
                      type: FileType.custom,
                      allowedExtensions: ['mp3', 'm4a', 'wav', 'ogg'],
                    );
                    if (files.isEmpty || !dialogContext.mounted) return;
                    final file = files.single;
                    final bytes = await file.readAsBytes();
                    if (bytes.length > 5 * 1024 * 1024 || bytes.isEmpty) {
                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        const SnackBar(content: Text('Choose a non-empty audio file up to 5 MB.')),
                      );
                      return;
                    }
                    setDialogState(() {
                      selectedAudio = file;
                      audio.clear();
                    });
                  },
                  icon: const Icon(Icons.upload_file),
                  label: Text(selectedAudio == null ? 'Choose audio file (max 5 MB)' : 'Selected: ${selectedAudio!.name}'),
                ),
                TextFormField(controller: sentence, decoration: const InputDecoration(labelText: 'Example sentence'), maxLines: 2),
                TextFormField(controller: speaker, decoration: const InputDecoration(labelText: 'Speaker / reviewer name'), validator: _required),
                TextFormField(controller: dialect, decoration: const InputDecoration(labelText: 'Dialect or usage note'), maxLines: 2),
                const SizedBox(height: 8),
                const Text('New and edited entries remain pending until a knowledgeable Lukenye speaker checks the exact wording, meaning and recording.', style: TextStyle(fontSize: 12)),
              ]),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            if (form.currentState!.validate()) Navigator.pop(dialogContext, true);
          }, child: const Text('Save pending entry')),
        ],
      )),
    );
    if (confirmed == true) {
      try {
        String? storagePath;
        if (selectedAudio != null) {
          final file = selectedAudio!;
          final user = db.auth.currentUser;
          if (user == null) throw StateError('Sign in again before uploading.');
          final ext = file.extension!.toLowerCase();
          const mime = {'mp3': 'audio/mpeg', 'm4a': 'audio/mp4', 'wav': 'audio/wav', 'ogg': 'audio/ogg'};
          storagePath = '${user.id}/${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 32)}.$ext';
          final bucket = db.storage.from('learning-audio');
          final bytes = await file.readAsBytes();
          if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) throw StateError('Audio files must be no larger than 5 MB.');
          await bucket.uploadBinary(storagePath, bytes,
              fileOptions: FileOptions(contentType: mime[ext]!, upsert: false));
          audio.text = bucket.getPublicUrl(storagePath)
              .replaceFirst('/object/public/', '/object/authenticated/');
        } else if (entry != null && audio.text.trim() == (entry['audio_url']?.toString() ?? '')) {
          storagePath = entry['storage_path']?.toString();
        }
        final payload = <String, dynamic>{
          'storage_path': storagePath,
          'lukenye_text': lukenye.text.trim(),
          'english_gloss': gloss.text.trim(),
          'pronunciation_guide': guide.text.trim().isEmpty ? null : guide.text.trim(),
          'audio_url': audio.text.trim().isEmpty ? null : audio.text.trim(),
          'sample_sentence': sentence.text.trim().isEmpty ? null : sentence.text.trim(),
          'speaker_name': speaker.text.trim(),
          'dialect_note': dialect.text.trim().isEmpty ? null : dialect.text.trim(),
          'review_status': 'pending',
          'is_demo': false,
        };
        if (entry == null) {
          final prior = await db.from('learning_pronunciation_entries')
              .select('sort_order').order('sort_order', ascending: false).limit(1);
          payload['sort_order'] = prior.isEmpty ? 1 : (prior.first['sort_order'] as num).toInt() + 1;
          await db.from('learning_pronunciation_entries').insert(payload);
        } else {
          await db.from('learning_pronunciation_entries').update(payload)
              .eq('id', entry['id']);
        }
        _notice('Vocabulary entry saved as pending review.');
        _refresh();
      } catch (error) {
        _notice('Could not save vocabulary entry: $error');
      }
    }
    for (final controller in [lukenye, gloss, guide, audio, sentence, speaker, dialect]) {
      controller.dispose();
    }
  }

  Future<void> _bulkUploadAudio(List<Map<String, dynamic>> entries) async {
    if (entries.isEmpty) {
      _notice('Add vocabulary entries before attaching recordings.');
      return;
    }
    final selection = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['mp3', 'm4a', 'wav', 'ogg'],
      allowMultiple: true,
    );
    if (selection.isEmpty || !mounted) return;
    final files = selection;
    if (files.length > entries.length) {
      _notice('You selected ${files.length} files but only ${entries.length} vocabulary entries are available. Add entries or select fewer files.');
      return;
    }
    if (files.length > 25) {
      _notice('Choose up to 25 audio files, 5 MB each and 50 MB total.');
      return;
    }
    final sizes = <int>[];
    try {
      for (final file in files) {
        sizes.add((await file.readAsBytes()).length);
      }
    } catch (error) {
      _notice('Could not read selected audio files: $error');
      return;
    }
    if (!mounted) return;
    if (sizes.any((size) => size <= 0 || size > 5 * 1024 * 1024) ||
        sizes.fold<int>(0, (total, size) => total + size) > 50 * 1024 * 1024) {
      _notice('Choose up to 25 audio files, 5 MB each and 50 MB total.');
      return;
    }

    final assignments = <int, String?>{};
    final form = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Bulk attach pronunciation recordings'),
          content: SizedBox(
            width: 560,
            child: Form(
              key: form,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Assign each file to exactly one vocabulary entry. Each recording stays pending until a fluent speaker approves it.'),
                    const SizedBox(height: 12),
                    for (var index = 0; index < files.length; index++)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(files[index].name,
                                  style: const TextStyle(fontWeight: FontWeight.w600)),
                              Text('${(sizes[index] / (1024 * 1024)).toStringAsFixed(2)} MB'),
                              DropdownButtonFormField<String>(
                                initialValue: assignments[index],
                                decoration: const InputDecoration(labelText: 'Vocabulary entry'),
                                items: entries.map((entry) {
                                  final id = entry['id'].toString();
                                  final word = entry['lukenye_text']?.toString() ?? 'Untitled';
                                  final gloss = entry['english_gloss']?.toString() ?? '';
                                  return DropdownMenuItem(
                                    value: id,
                                    child: Text('$word — $gloss', overflow: TextOverflow.ellipsis),
                                  );
                                }).toList(),
                                onChanged: (value) => setDialogState(() => assignments[index] = value),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final selected = assignments.values.whereType<String>().toList();
                if (selected.length != files.length || selected.toSet().length != files.length) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(content: Text('Assign every file to a different vocabulary entry.')),
                  );
                  return;
                }
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Upload recordings'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;

    final user = db.auth.currentUser;
    if (user == null) {
      _notice('Sign in again before uploading recordings.');
      return;
    }
    const mimeTypes = {
      'mp3': 'audio/mpeg',
      'm4a': 'audio/mp4',
      'wav': 'audio/wav',
      'ogg': 'audio/ogg',
    };
    final bucket = db.storage.from('learning-audio');
    final uploadedPaths = <String>[];
    final changedEntries = <Map<String, dynamic>>[];
    try {
      for (var index = 0; index < files.length; index++) {
        final file = files[index];
        final entryId = assignments[index]!;
        final entry = entries.firstWhere((item) => item['id'].toString() == entryId);
        final extension = file.extension?.toLowerCase() ?? '';
        final mimeType = mimeTypes[extension];
        if (mimeType == null) throw StateError('Unsupported audio format: ${file.name}');
        final bytes = await file.readAsBytes();
        if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
          throw StateError('Audio files must be non-empty and no larger than 5 MB.');
        }
        final path = '${user.id}/bulk_${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 32)}_$index.$extension';
        await bucket.uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: false),
        );
        uploadedPaths.add(path);
        changedEntries.add(entry);
        final authenticatedUrl = bucket.getPublicUrl(path)
            .replaceFirst('/object/public/', '/object/authenticated/');
        await db.from('learning_pronunciation_entries').update({
          'storage_path': path,
          'audio_url': authenticatedUrl,
          'review_status': 'pending',
          'is_demo': false,
        }).eq('id', entryId);
      }
      _notice('Uploaded ${files.length} recordings. All entries remain pending speaker review.');
      _refresh();
    } catch (error) {
      for (final entry in changedEntries.reversed) {
        try {
          await db.from('learning_pronunciation_entries').update({
            'storage_path': entry['storage_path'],
            'audio_url': entry['audio_url'],
            'review_status': entry['review_status'],
            'is_demo': entry['is_demo'],
          }).eq('id', entry['id']);
        } catch (_) {}
      }
      if (uploadedPaths.isNotEmpty) {
        try {
          await bucket.remove(uploadedPaths);
        } catch (_) {}
      }
      _notice('Bulk audio upload failed; uploaded files were cleaned up where possible: $error');
      _refresh();
    }
  }

  Future<void> _setReviewStatus(Map<String, dynamic> entry, String status) async {
    if (status == 'approved') {
      final audioUrl = entry['audio_url']?.toString() ?? '';
      if (!audioUrl.startsWith('https://') ||
          (entry['lukenye_text']?.toString().trim().isEmpty ?? true) ||
          (entry['english_gloss']?.toString().trim().isEmpty ?? true) ||
          (entry['speaker_name']?.toString().trim().isEmpty ?? true)) {
        _notice('Add the verified word, meaning, speaker name and HTTPS recording before approval.');
        return;
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Approve vocabulary and audio?'),
          content: const Text('Confirm that a fluent Lukenye speaker verified the exact spelling, meaning, natural pronunciation and sample sentence, and gave permission for this recording to be published.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Confirm approval')),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    try {
      await db.from('learning_pronunciation_entries').update({
        'review_status': status,
        'is_demo': false,
      }).eq('id', entry['id']);
      _notice(status == 'approved' ? 'Vocabulary and recording approved.' : 'Review status updated.');
      _refresh();
    } on PostgrestException catch (error) {
      _notice('Could not update review status: ${error.message}');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Vocabulary & pronunciation'),
      actions: [IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh))],
    ),
    body: FutureBuilder<_VocabularyAdminData>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return Center(child: Text('Could not load vocabulary: ${snapshot.error}'));
        final data = snapshot.data;
        if (data == null || !data.allowed) return const Center(child: Text('Learning editor access is restricted.'));
        return ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Speaker-reviewed Lukenye', style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Text('Add words and phrases supplied by fluent speakers. Entries remain hidden from learners until their text and permission-cleared recording are approved.'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => _editEntry(),
                icon: const Icon(Icons.add),
                label: const Text('Add vocabulary entry'),
              ),
              OutlinedButton.icon(
                onPressed: data.entries.isEmpty ? null : () => _bulkUploadAudio(data.entries),
                icon: const Icon(Icons.library_music_outlined),
                label: const Text('Bulk upload audio'),
              ),
            ],
          ),
          for (final entry in data.entries)
            Card(
              child: ListTile(
                title: Text(entry['lukenye_text']?.toString() ?? 'Untitled entry'),
                subtitle: Text(_entrySubtitle(entry)),
                isThreeLine: true,
                trailing: PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'edit') _editEntry(entry: entry);
                    if (value == 'review') _setReviewStatus(entry, 'in_review');
                    if (value == 'approve') _setReviewStatus(entry, 'approved');
                    if (value == 'reopen') _setReviewStatus(entry, 'pending');
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'edit', child: Text('Edit entry')),
                    if (entry['review_status'] != 'in_review')
                      const PopupMenuItem(value: 'review', child: Text('Mark in review')),
                    if (entry['review_status'] != 'approved')
                      const PopupMenuItem(value: 'approve', child: Text('Approve text and audio')),
                    if (entry['review_status'] == 'approved')
                      const PopupMenuItem(value: 'reopen', child: Text('Reopen review')),
                  ],
                ),
              ),
            ),
          if (data.entries.isEmpty) const Padding(
            padding: EdgeInsets.all(20),
            child: Text('No vocabulary entries yet. Add a speaker-supplied entry to begin the review process.'),
          ),
        ]);
      },
    ),
  );
}

class _VocabularyAdminData {
  const _VocabularyAdminData({required this.allowed, this.entries = const []});
  final bool allowed;
  final List<Map<String, dynamic>> entries;
}

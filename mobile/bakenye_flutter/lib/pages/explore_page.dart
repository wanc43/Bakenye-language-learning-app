import 'demo_preview.dart';
import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'vocabulary_page.dart';
import 'documents_page.dart';
import 'contributor_verification_page.dart';
import '../widgets/published_admin_media_section.dart';

class ExplorePage extends StatefulWidget {
  const ExplorePage({super.key, required this.supabaseConfigured, this.onOpenMusic});
  final bool supabaseConfigured;
  final VoidCallback? onOpenMusic;
  @override
  State<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<ExplorePage> {
  late Future<List<Map<String, dynamic>>> _records;
  String? _selectedRecordType;
  @override
  void initState() { super.initState(); _records = _load(); }

  @override
  void didUpdateWidget(covariant ExplorePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.supabaseConfigured && widget.supabaseConfigured) {
      setState(() => _records = _load());
    }
  }

  Future<List<Map<String, dynamic>>> _load() async {
    if (!widget.supabaseConfigured) return [];
    final rows = await Supabase.instance.client.from('cultural_records')
      .select('id, record_type, title, summary, body, contributor_display_name, contributor_role, source_attribution, audio_url, media_url, media_path, media_paths, collection_key, language_code, source_reference')
      .eq('is_published', true).eq('review_status', 'approved')
      .eq('permission_confirmed', true).order('published_at', ascending: false).limit(50);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> _contribute() async {
    if (!widget.supabaseConfigured || Supabase.instance.client.auth.currentUser == null) {
      _message('Sign in from Profile to submit a cultural contribution.');
      return;
    }
    final submitted = await showDialog<bool>(
      context: context, builder: (_) => const _ContributionDialog());
    if (submitted == true && mounted) {
      _message('Contribution received. It remains private until reviewed.');
    }
  }

  void _openVerification() {
    if (!widget.supabaseConfigured || Supabase.instance.client.auth.currentUser == null) {
      _message('Sign in from Profile to request contributor verification.');
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => const ContributorVerificationPage()));
  }

  void _message(String value) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListView(key: const ValueKey('explore-scroll'), padding: const EdgeInsets.fromLTRB(20, 14, 20, 28), children: [
      Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('IDENTITY · MEMORY · COMMUNITY', style: TextStyle(color: colors.onPrimaryContainer, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1.2)),
          const SizedBox(height: 12),
          Text('Explore Bakenye heritage.', style: TextStyle(color: colors.onPrimaryContainer, fontSize: 25, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('Stories, histories, language resources and cultural memory—shared with consent and reviewed before publication.', style: TextStyle(color: colors.onPrimaryContainer, height: 1.5)),
        ]),
      ),
      const SizedBox(height: 20),
      const PublishedAdminMediaSection(area: 'explore'),
      const Text('Explore collections', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      _CollectionTile(icon: Icons.menu_book_rounded, title: 'Cultural articles & stories', detail: 'Documented traditions, personal accounts and community stories.', selected: _selectedRecordType == 'article', onTap: () => setState(() => _selectedRecordType = 'article')),
      _CollectionTile(icon: Icons.mic_none_rounded, title: 'Oral histories', detail: 'First-hand memories contributed by elders and knowledgeable speakers.', selected: _selectedRecordType == 'oral_history', onTap: () => setState(() => _selectedRecordType = 'oral_history')),
      _CollectionTile(icon: Icons.account_tree_outlined, title: 'Clan & historical records', detail: 'Carefully attributed records reviewed by cultural authorities.', selected: _selectedRecordType == 'clan_history', onTap: () => setState(() => _selectedRecordType = 'clan_history')),
      _CollectionTile(icon: Icons.archive_outlined, title: 'Digital cultural archives', detail: 'Approved photographs, documents, audio and historical materials.', selected: _selectedRecordType == 'archive_item', onTap: () => setState(() => _selectedRecordType = 'archive_item')),
      _CollectionTile(icon: Icons.translate_rounded, title: 'Language & pronunciation', detail: 'Verified Lukenye vocabulary and native-speaker recordings.', onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => VocabularyPage(supabaseConfigured: widget.supabaseConfigured)))),
      Card(child: ListTile(
        leading: const Icon(Icons.library_music_rounded),
        title: const Text('Lukenye music archive'),
        subtitle: const Text('Approved music and recordings with documented permission.'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: widget.onOpenMusic,
      )),
      const SizedBox(height: 18),
      Row(children: [
        Expanded(child: Text(_selectedRecordType == null ? 'Published cultural records' : 'Published ${_selectedRecordType!.replaceAll('_', ' ')} records', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold))),
        if (_selectedRecordType != null) TextButton(onPressed: () => setState(() => _selectedRecordType = null), child: const Text('All')),
        IconButton(onPressed: () => setState(() => _records = _load()), icon: const Icon(Icons.refresh_rounded)),
      ]),
      const DemoPreview(section: 'Explore'),
      FutureBuilder<List<Map<String, dynamic>>>(
        future: _records,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()));
          if (snapshot.hasError) return _ArchiveNotice(text: 'The cultural archive is unavailable. Check your connection and retry.', action: TextButton(onPressed: () => setState(() => _records = _load()), child: const Text('Retry')));
          final allItems = snapshot.data ?? [];
          final items = _selectedRecordType == null ? allItems : allItems.where((item) => item['record_type'] == _selectedRecordType).toList();
          if (items.isEmpty) return _ArchiveNotice(text: _selectedRecordType == null ? 'The archive is being prepared. No cultural records have been approved for publication yet. Submissions will be checked for source, consent and cultural accuracy before appearing here.' : 'There are no approved records in this collection yet. Reviewed contributions will appear here when they are ready.');
          return Column(children: items.map((item) => Card(child: ListTile(
            leading: const Icon(Icons.auto_stories_rounded),
            title: Text(item['title']?.toString() ?? ''),
            subtitle: Text(item['summary']?.toString() ?? ''),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _RecordPage(record: item))),
          ))).toList());
        },
      ),
      const SizedBox(height: 16),
      Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Contribute to the archive', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        const Text('Elders, native speakers, cultural leaders, historians, diaspora members and partner institutions can submit material for editorial review.'),
        const SizedBox(height: 12),
        SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _contribute, icon: const Icon(Icons.volunteer_activism_rounded), label: const Text('Submit a story or record'))),
      ]))),
      const SizedBox(height: 10),
      Card(child: ListTile(
        leading: const Icon(Icons.verified_user_outlined),
        title: const Text('Contributor verification'),
        subtitle: const Text('Request recognition as a knowledgeable contributor or partner.'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: _openVerification,
      )),
      const SizedBox(height: 8),
      Text('Partnerships and archive access will be listed with permission from the relevant people and institutions.', style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12, height: 1.5)),
    ]);
  }
}

class _CollectionTile extends StatelessWidget {
  const _CollectionTile({required this.icon, required this.title, required this.detail, this.onTap, this.selected = false});
  final IconData icon; final String title; final String detail;
  final VoidCallback? onTap; final bool selected;
  @override
  Widget build(BuildContext context) => Card(
    color: selected ? Theme.of(context).colorScheme.secondaryContainer : null,
    child: ListTile(
      leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(detail),
      trailing: onTap == null ? null : const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    ));
}

class _ArchiveNotice extends StatelessWidget {
  const _ArchiveNotice({required this.text, this.action});
  final String text; final Widget? action;
  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(text, style: const TextStyle(height: 1.5)),
    if (action != null) Align(alignment: Alignment.centerRight, child: action!),
  ])));
}

class _RecordPage extends StatefulWidget {
  const _RecordPage({required this.record});
  final Map<String, dynamic> record;

  @override
  State<_RecordPage> createState() => _RecordPageState();
}

class _RecordPageState extends State<_RecordPage> {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<void>? _completionSubscription;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _completionSubscription = _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
  }

  Future<void> _toggleAudio(String url) async {
    try {
      if (_playing) {
        await _player.pause();
        if (mounted) setState(() => _playing = false);
      } else {
        await _player.play(UrlSource(url));
        if (mounted) setState(() => _playing = true);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This recording could not be played.')),
        );
      }
    }
  }

  @override
  void dispose() {
    _completionSubscription?.cancel();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final record = widget.record;
    final mediaPath = record['media_path']?.toString() ?? '';
    final rawMediaPaths = record['media_paths'];
    final mediaPaths = rawMediaPaths is List
        ? rawMediaPaths.map((path) => path.toString()).where((path) => path.isNotEmpty).toSet().toList()
        : <String>[];
    if (mediaPaths.isEmpty && mediaPath.isNotEmpty) mediaPaths.add(mediaPath);
    final audioUrl = record['audio_url']?.toString() ?? '';

    return Scaffold(
      appBar: AppBar(title: Text(record['title']?.toString() ?? 'Cultural record')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            (record['record_type'] ?? 'Cultural record')
                .toString()
                .replaceAll('_', ' ')
                .toUpperCase(),
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            record['title']?.toString() ?? '',
            style: const TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Text(
            record['summary']?.toString() ?? '',
            style: const TextStyle(fontSize: 16, height: 1.5),
          ),
          if (mediaPaths.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text('Attachments', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            for (final path in mediaPaths)
              _ArchiveAttachment(storagePath: path),
          ],
          if (audioUrl.startsWith('https://')) ...[
            const SizedBox(height: 16),
            Card(
              child: ListTile(
                leading: const Icon(Icons.headphones_rounded),
                title: const Text('Listen to this recording'),
                subtitle: const Text('Audio shared with permission.'),
                trailing: IconButton(
                  tooltip: _playing ? 'Pause recording' : 'Play recording',
                  onPressed: () => _toggleAudio(audioUrl),
                  icon: Icon(
                    _playing
                        ? Icons.pause_circle_filled_rounded
                        : Icons.play_circle_fill_rounded,
                    size: 32,
                  ),
                ),
              ),
            ),
          ],
          const Divider(height: 30),
          Text(
            record['body']?.toString() ?? '',
            style: const TextStyle(fontSize: 16, height: 1.7),
          ),
          const SizedBox(height: 24),
          if ((record['contributor_display_name'] ?? '').toString().isNotEmpty)
            Text('Contributor: ${record['contributor_display_name']}'),
          if ((record['contributor_role'] ?? '').toString().isNotEmpty)
            Text(
              'Contributor role (self-described): ${record['contributor_role'].toString().replaceAll('_', ' ')}',
            ),
          if ((record['source_attribution'] ?? '').toString().isNotEmpty)
            Text('Source: ${record['source_attribution']}'),
          if ((record['source_reference'] ?? '').toString().isNotEmpty)
            Text('Reference: ${record['source_reference']}'),
          if ((record['language_code'] ?? '').toString().isNotEmpty)
            Text('Language: ${record['language_code']}'),
        ],
      ),
    );
  }
}

class _ArchiveAttachment extends StatelessWidget {
  const _ArchiveAttachment({required this.storagePath});
  final String storagePath;

  @override
  Widget build(BuildContext context) {
    final extension = storagePath.split('.').last.toLowerCase();
    final name = storagePath.split('/').last;
    return FutureBuilder<String>(
      future: Supabase.instance.client.storage
          .from('cultural-media').createSignedUrl(storagePath, 3600),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return ListTile(
            leading: const Icon(Icons.attach_file_rounded),
            title: Text(name),
            subtitle: const Text('Attachment unavailable.'),
          );
        }
        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(),
          );
        }
        final signedUrl = snapshot.data!;
        if (['jpg', 'jpeg', 'png', 'webp'].contains(extension)) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.network(
                signedUrl,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => ListTile(
                  leading: const Icon(Icons.image_not_supported_outlined),
                  title: Text(name),
                  subtitle: const Text('Image preview unavailable.'),
                ),
              ),
            ),
          );
        }
        if (['mp3', 'm4a', 'wav', 'ogg'].contains(extension)) {
          return _ArchiveAudioAttachment(url: signedUrl, name: name);
        }
        if (extension == 'pdf' || extension == 'docx') {
          final mimeType = extension == 'pdf'
              ? 'application/pdf'
              : 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
          return Card(
            child: ListTile(
              leading: Icon(extension == 'pdf'
                  ? Icons.picture_as_pdf_outlined
                  : Icons.description_outlined),
              title: Text(name),
              subtitle: Text(extension.toUpperCase()),
              trailing: const Icon(Icons.open_in_new_rounded),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => CommunityDocumentReaderPage(
                  bucket: 'cultural-media',
                  document: {
                    'id': storagePath.hashCode.toString(),
                    'title': name,
                    'file_name': name,
                    'storage_path': storagePath,
                    'mime_type': mimeType,
                  },
                ),
              )),
            ),
          );
        }
        return ListTile(
          leading: const Icon(Icons.attach_file_rounded),
          title: Text(name),
          subtitle: const Text('This attachment format cannot be previewed in the app.'),
        );
      },
    );
  }
}

class _ArchiveAudioAttachment extends StatefulWidget {
  const _ArchiveAudioAttachment({required this.url, required this.name});
  final String url;
  final String name;

  @override
  State<_ArchiveAudioAttachment> createState() => _ArchiveAudioAttachmentState();
}

class _ArchiveAudioAttachmentState extends State<_ArchiveAudioAttachment> {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<void>? _completion;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _completion = _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
  }

  Future<void> _toggle() async {
    try {
      if (_playing) {
        await _player.pause();
        if (mounted) setState(() => _playing = false);
      } else {
        await _player.play(UrlSource(widget.url));
        if (mounted) setState(() => _playing = true);
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This audio attachment could not be played.')),
      );
    }
  }

  @override
  void dispose() {
    _completion?.cancel();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: const Icon(Icons.headphones_rounded),
      title: Text(widget.name),
      subtitle: const Text('Audio contribution'),
      trailing: IconButton(
        tooltip: _playing ? 'Pause' : 'Play',
        onPressed: _toggle,
        icon: Icon(_playing ? Icons.pause_circle : Icons.play_circle),
      ),
    ),
  );
}

class _ContributionDialog extends StatefulWidget {
  const _ContributionDialog();
  @override
  State<_ContributionDialog> createState() => _ContributionDialogState();
}

String _mimeType(String extension) => switch (extension) {
  'jpg' || 'jpeg' => 'image/jpeg',
  'png' => 'image/png',
  'webp' => 'image/webp',
  'mp3' => 'audio/mpeg',
  'm4a' => 'audio/mp4',
  'wav' => 'audio/wav',
  'ogg' => 'audio/ogg',
  'pdf' => 'application/pdf',
  'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  _ => 'application/octet-stream',
};

class _ContributionDialogState extends State<_ContributionDialog> {
  final _title = TextEditingController();
  final _content = TextEditingController();
  final _name = TextEditingController();
  final _source = TextEditingController();
  String _type = 'oral_history';
  String _role = 'community_member';
  String _accessLevel = 'community';
  bool _consent = false;
  bool _saving = false;
  List<PlatformFile> _attachments = [];
  String? _collectionKey;
  bool _uploading = false;

  Future<void> _chooseAttachment() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowMultiple: true,
        allowedExtensions: ['jpg','jpeg','png','webp','mp3','m4a','wav','ogg','pdf','docx'],
      );
      if (files.isEmpty || !mounted) return;
      if (files.length > 10) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Choose no more than 10 files per contribution.')));
        return;
      }
      var totalBytes = 0;
      for (final file in files) {
        final size = file.lengthSync() ?? await file.length();
        totalBytes += size;
        if (size == 0 || size > 15 * 1024 * 1024) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${file.name} is empty or exceeds 15 MB.')));
          return;
        }
      }
      if (totalBytes > 50 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The total attachment size cannot exceed 50 MB.')));
        return;
      }
      setState(() => _attachments = files);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Could not open the file picker. Try another file source.')));
    }
  }

  @override
  void dispose() { _title.dispose(); _content.dispose(); _name.dispose(); _source.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (!_consent || _collectionKey == null || _title.text.trim().length < 3 || _content.text.trim().length < 20) return;
    setState(() { _saving = true; _uploading = _attachments.isNotEmpty; });
    final uploadedPaths = <String>[];
    try {
      final db = Supabase.instance.client;
      final user = db.auth.currentUser!;
      for (var index = 0; index < _attachments.length; index++) {
        final file = _attachments[index];
        final bytes = await file.readAsBytes();
        if (bytes.isEmpty || bytes.length > 15 * 1024 * 1024) {
          throw StateError('Each attachment must be non-empty and no larger than 15 MB.');
        }
        final extension = (file.extension ?? 'bin').toLowerCase();
        final path = '${user.id}/${DateTime.now().microsecondsSinceEpoch}_${index}.$extension';
        await db.storage.from('cultural-media').uploadBinary(
          path, bytes,
          fileOptions: FileOptions(contentType: _mimeType(extension), upsert: false),
        );
        uploadedPaths.add(path);
      }
      await db.from('cultural_submissions').insert({
        'submitted_by': user.id,
        'submission_type': _type,
        'collection_key': _collectionKey,
        'title': _title.text.trim(),
        'content': _content.text.trim(),
        'contributor_display_name': _name.text.trim().isEmpty ? null : _name.text.trim(),
        'contributor_role': _role,
        'source_attribution': _source.text.trim(),
        'permission_confirmed': true,
        'review_status': 'pending',
        'access_level': _accessLevel,
        'media_path': uploadedPaths.isEmpty ? null : uploadedPaths.first,
        'media_paths': uploadedPaths,
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (uploadedPaths.isNotEmpty) {
        try { await Supabase.instance.client.storage.from('cultural-media').remove(uploadedPaths); } catch (_) {}
      }
      if (mounted) {
        setState(() { _saving = false; _uploading = false; });
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Submission failed. Check your connection and try again.')));
      }
    }
  }
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Contribute to the archive'),
    content: SizedBox(width: 480, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: _title, maxLength: 180, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Title')),
      DropdownButtonFormField<String>(
        value: _collectionKey,
        decoration: const InputDecoration(labelText: 'Choose archive collection'),
        items: const [
          DropdownMenuItem(value: 'history', child: Text('History & origins')),
          DropdownMenuItem(value: 'traditions', child: Text('Traditions & practices')),
          DropdownMenuItem(value: 'oral_history', child: Text('Oral histories')),
          DropdownMenuItem(value: 'language', child: Text('Lukenye language')),
          DropdownMenuItem(value: 'music', child: Text('Music & songs')),
          DropdownMenuItem(value: 'photographs', child: Text('Photographs & visual records')),
          DropdownMenuItem(value: 'documents', child: Text('Documents & references')),
          DropdownMenuItem(value: 'community_stories', child: Text('Community stories')),
          DropdownMenuItem(value: 'events', child: Text('Events & gatherings')),
        ],
        onChanged: _saving ? null : (value) => setState(() => _collectionKey = value),
      ),
      DropdownButtonFormField<String>(value: _type, decoration: const InputDecoration(labelText: 'Contribution type'), items: const [
        DropdownMenuItem(value: 'article', child: Text('Cultural article')),
        DropdownMenuItem(value: 'oral_history', child: Text('Oral history')),
        DropdownMenuItem(value: 'clan_history', child: Text('Clan or family history')),
        DropdownMenuItem(value: 'archive_item', child: Text('Archive record')),
        DropdownMenuItem(value: 'language_resource', child: Text('Language resource')),
        DropdownMenuItem(value: 'audio_recording', child: Text('Audio recording description')),
      ], onChanged: _saving ? null : (v) => setState(() => _type = v ?? _type)),
      TextField(controller: _content, minLines: 4, maxLines: 8, maxLength: 30000, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Story or contribution')),
      TextField(controller: _name, decoration: const InputDecoration(labelText: 'Contributor name (optional)')),
      DropdownButtonFormField<String>(value: _role, decoration: const InputDecoration(labelText: 'Contributor role (self-described)'), items: const [
        DropdownMenuItem(value: 'elder', child: Text('Elder')),
        DropdownMenuItem(value: 'native_speaker', child: Text('Native speaker')),
        DropdownMenuItem(value: 'cultural_leader', child: Text('Cultural leader')),
        DropdownMenuItem(value: 'historian', child: Text('Historian')),
        DropdownMenuItem(value: 'community_member', child: Text('Community member')),
        DropdownMenuItem(value: 'institution', child: Text('Institution')),
      ], onChanged: _saving ? null : (v) => setState(() => _role = v ?? _role)),
      TextField(controller: _source, maxLines: 2, decoration: const InputDecoration(labelText: 'Source, context or permission details')),
      DropdownButtonFormField<String>(
        value: _accessLevel,
        decoration: const InputDecoration(labelText: 'Who may view this if approved?'),
        items: const [
          DropdownMenuItem(value: 'public', child: Text('Public · anyone')),
          DropdownMenuItem(value: 'community', child: Text('Community · signed-in members')),
          DropdownMenuItem(value: 'restricted', child: Text('Restricted · administrators only')),
        ],
        onChanged: _saving ? null : (value) =>
          setState(() => _accessLevel = value ?? _accessLevel),
      ),

      const Text('Do not include private contact details or identifying information about other people. Contributors under 18 should seek support from a trusted adult before submitting.', style: TextStyle(fontSize: 12, height: 1.4)),
      CheckboxListTile(contentPadding: EdgeInsets.zero, value: _consent, onChanged: _saving ? null : (v) => setState(() => _consent = v ?? false),
        controlAffinity: ListTileControlAffinity.leading,
        title: const Text('I have permission to share this material and understand it will be reviewed before publication.')),
      OutlinedButton.icon(
        onPressed: _saving ? null : _chooseAttachment,
        icon: const Icon(Icons.attach_file_rounded),
        label: Text(_attachments.isEmpty ? 'Attach files · up to 10 (15 MB each)' : '${_attachments.length} file(s) selected'),
      ),
      if (_uploading) const LinearProgressIndicator(),
    ]))),
    actions: [
      TextButton(onPressed: _saving ? null : () => Navigator.of(context).pop(false), child: const Text('Cancel')),
      FilledButton(onPressed: _saving || !_consent || _collectionKey == null || _title.text.trim().length < 3 || _content.text.trim().length < 20 ? null : _submit, child: Text(_saving ? 'Submitting…' : 'Submit for review')),
    ],
  );
}

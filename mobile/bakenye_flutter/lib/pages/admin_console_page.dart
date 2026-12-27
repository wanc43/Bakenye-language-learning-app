import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

import 'documents_page.dart';
import 'admin_media_manager_page.dart';
import 'admin_learning_studio_page.dart';
import 'admin_group_requests_page.dart';
import '../widgets/voice_note_widgets.dart';

class AdminConsolePage extends StatefulWidget {
  const AdminConsolePage({super.key});

  @override
  State<AdminConsolePage> createState() => _AdminConsolePageState();
}

class _AdminConsolePageState extends State<AdminConsolePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 7, vsync: this);
  late Future<_AdminData> _data = _load();

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<_AdminData> _load() async {
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return const _AdminData(allowed: false);
    final profile = await db.from('profiles').select('role,status')
        .eq('id', user.id).maybeSingle();
    if (profile == null ||
        !['admin', 'super_admin'].contains(profile['role']) ||
        profile['status'] != 'active') {
      return const _AdminData(allowed: false);
    }

    final results = await Future.wait([
      db.from('cultural_submissions')
          .select('id,submitted_by,submission_type,collection_key,title,content,contributor_display_name,contributor_role,source_attribution,permission_confirmed,access_level,media_path,media_paths,created_at')
          .eq('review_status', 'pending')
          .order('created_at').limit(50),
      db.from('community_posts')
          .select('id,title,body,category,created_at,audio_path,audio_duration_ms')
          .eq('moderation_status', 'pending')
          .order('created_at').limit(50),
      db.from('community_reports')
          .select('id,post_id,reason,details,status,created_at')
          .inFilter('status', ['open', 'under_review'])
          .order('created_at').limit(50),
      db.from('app_news').select('id,title,is_published,created_at')
          .order('created_at', ascending: false).limit(10),
      db.from('community_announcements')
          .select('id,title,is_published,created_at')
          .order('created_at', ascending: false).limit(10),
      db.from('community_events')
          .select('id,title,status,starts_at')
          .order('starts_at', ascending: false).limit(10),
      db.from('contributor_verification_requests')
          .select('id,user_id,display_name,contributor_role,experience_summary,community_references,status,created_at')
          .inFilter('status', ['pending', 'in_review'])
          .order('created_at').limit(50),
      db.from('video_clips').select('id,title,caption,collection_key,storage_path,permission_confirmed,created_at')
          .eq('review_status', 'pending').order('created_at').limit(50),
      db.from('community_documents')
          .select('id,title,description,collection_key,file_name,storage_path,mime_type,file_size,contributor_display_name,permission_confirmed,created_at')
          .eq('review_status', 'pending').order('created_at').limit(50),
    ]);
    List<Map<String, dynamic>> rows(int index) =>
        (results[index] as List).map((row) =>
            Map<String, dynamic>.from(row as Map)).toList();
    return _AdminData(
      allowed: true,
      culturalSubmissions: rows(0),
      posts: rows(1),
      reports: rows(2),
      news: rows(3),
      announcements: rows(4),
      events: rows(5),
      verificationRequests: rows(6),
      videos: rows(7),
      documents: rows(8),
    );
  }

  void _refresh() => setState(() => _data = _load());

  Future<void> _reviewDocument(String id, bool approve) async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      await Supabase.instance.client.from('community_documents').update({
        'review_status': approve ? 'approved' : 'rejected',
        'is_published': approve,
        'reviewed_by': user.id,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', id);
      _message(approve
          ? 'Document approved and published to the community library.'
          : 'Document rejected.');
      _refresh();
    } catch (_) {
      _message('Could not update this document. Check admin permissions.');
    }
  }

  Future<void> _reviewVideo(String id, bool approve) async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      await Supabase.instance.client.from('video_clips').update({
        'review_status': approve ? 'approved' : 'rejected',
        'is_published': approve,
        'reviewed_by': user.id,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', id);
      _message(approve ? 'Video approved and published.' : 'Video rejected.');
      _refresh();
    } catch (_) { _message('Could not update this video.'); }
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _reviewCulturalSubmission(Map<String, dynamic> submission, bool approve) async {
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return;
    final id = submission['id'].toString();
    try {
      if (approve) {
        final type = submission['submission_type'] == 'audio_recording'
            ? 'archive_item' : submission['submission_type'].toString();
        await db.from('cultural_records').upsert({
          'record_type': type,
          'source_submission_id': id,
          'media_path': submission['media_path'],
          'media_paths': submission['media_paths'] ?? (submission['media_path'] == null ? [] : [submission['media_path']]),
          'collection_key': submission['collection_key'] ?? 'community_stories',
          'access_level': submission['access_level'] ?? 'community',
          'title': submission['title'],
          'summary': '',
          'body': submission['content'],
          'contributor_display_name': submission['contributor_display_name'],
          'contributor_role': submission['contributor_role'],
          'source_attribution': submission['source_attribution'] ?? '',
          'permission_confirmed': submission['permission_confirmed'] == true,
          'review_status': 'approved',
          'is_published': true,
          'created_by': submission['submitted_by'],
          'published_by': user.id,
          'published_at': DateTime.now().toUtc().toIso8601String(),
        }, onConflict: 'source_submission_id');
      }
      await db.from('cultural_submissions').update({
        'review_status': approve ? 'approved' : 'rejected',
        'reviewed_by': user.id,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', id);
      _message(approve ? 'Contribution approved and added to the archive.' : 'Contribution rejected.');
      _refresh();
    } catch (_) {
      _message('Could not review this contribution. Check permissions and archive constraints.');
    }
  }

  Future<void> _reviewVerification(String id, String status) async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      await Supabase.instance.client
          .from('contributor_verification_requests').update({
        'status': status,
        'reviewed_by': user.id,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', id);
      _message(status == 'verified'
          ? 'Contributor marked as verified.'
          : 'Verification request rejected.');
      _refresh();
    } catch (_) {
      _message('Could not update the verification request.');
    }
  }

  Future<void> _moderatePost(String id, String status) async {
    try {
      await Supabase.instance.client.from('community_posts').update({
        'moderation_status': status,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', id);
      _message(status == 'approved' ? 'Post approved and published.' :
          status == 'rejected' ? 'Post rejected.' : 'Post hidden.');
      _refresh();
    } catch (_) {
      _message('Could not update the post. Check your admin permissions.');
    }
  }

  Future<void> _resolveReport(String id, String status) async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      await Supabase.instance.client.from('community_reports').update({
        'status': status,
        'reviewed_by': user.id,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', id);
      _message('Report marked as $status.');
      _refresh();
    } catch (_) {
      _message('Could not update this report.');
    }
  }

  Future<void> _publish(String kind) async {
    final title = TextEditingController();
    final summary = TextEditingController();
    final body = TextEditingController();
    final venue = TextEditingController();
    final location = TextEditingController();
    final organizer = TextEditingController();
    String category = kind == 'news' ? 'update' : 'community';
    String? audioPath;
    int? audioDurationMs;
    bool audioUploading = false;
    var dialogOpen = true;
    DateTime startsAt = DateTime.now().add(const Duration(days: 7));

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          Future<void> chooseDate() async {
            final date = await showDatePicker(
              context: context,
              initialDate: startsAt,
              firstDate: DateTime.now(),
              lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
            );
            if (date == null || !context.mounted) return;
            final time = await showTimePicker(
              context: context,
              initialTime: TimeOfDay.fromDateTime(startsAt),
            );
            if (time == null) return;
            setDialogState(() => startsAt = DateTime(
              date.year, date.month, date.day, time.hour, time.minute));
          }

          return AlertDialog(
            title: Text(kind == 'news' ? 'Publish news' :
                kind == 'announcement' ? 'Publish announcement' : 'Create event'),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(controller: title, maxLength: 180,
                      onChanged: (_) => setDialogState(() {}),
                      decoration: const InputDecoration(labelText: 'Title')),
                    if (kind == 'news')
                      TextField(controller: summary, maxLength: 300,
                        decoration: const InputDecoration(labelText: 'Short summary')),
                    if (kind != 'event')
                      DropdownButtonFormField<String>(
                        value: category,
                        decoration: const InputDecoration(labelText: 'Category'),
                        items: (kind == 'news'
                            ? const ['update','learning','heritage','community','partnership']
                            : const ['community','learning','heritage','safety'])
                            .map((v) => DropdownMenuItem(value: v,
                                child: Text(v[0].toUpperCase()+v.substring(1))))
                            .toList(),
                        onChanged: (v) =>
                            setDialogState(() => category = v ?? category),
                      ),
                    TextField(controller: body, minLines: 4, maxLines: 8,
                      onChanged: (_) => setDialogState(() {}),
                      maxLength: kind == 'news' ? 12000 : 10000,
                      decoration: InputDecoration(labelText:
                        kind == 'news' ? 'Article body' :
                        kind == 'announcement' ? 'Announcement details' : 'Event description')),
                    if (kind == 'news' || kind == 'announcement') ...[
                      const SizedBox(height: 8),
                      const Align(alignment: Alignment.centerLeft, child: Text('Optional audio narration', style: TextStyle(fontWeight: FontWeight.w600))),
                      VoiceNoteComposer(
                        onUploadingChanged: (value) {
                          if (dialogContext.mounted) setDialogState(() => audioUploading = value);
                        },
                        onUploaded: (path, durationMs) async {
                          if (!dialogOpen || !dialogContext.mounted) throw StateError('Publishing dialog was closed.');
                          setDialogState(() { audioPath = path; audioDurationMs = durationMs; });
                        },
                      ),
                      if (audioPath != null)
                        const Align(alignment: Alignment.centerLeft, child: Text('Voice narration attached.')),
                    ],
                    if (kind == 'event') ...[
                      TextField(controller: venue,
                        decoration: const InputDecoration(labelText: 'Venue')),
                      TextField(controller: location,
                        decoration: const InputDecoration(labelText: 'Location')),
                      TextField(controller: organizer,
                        decoration: const InputDecoration(labelText: 'Organizer')),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: chooseDate,
                        icon: const Icon(Icons.calendar_month_outlined),
                        label: Text('Starts: ${MaterialLocalizations.of(context).formatMediumDate(startsAt)} · ${TimeOfDay.fromDateTime(startsAt).format(context)}'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: audioUploading ? null : () =>
                    Navigator.of(dialogContext).pop(false),
                child: const Text('Cancel')),
              FilledButton(
                onPressed: audioUploading || title.text.trim().length < 3 ||
                    body.text.trim().isEmpty ? null : () =>
                      Navigator.of(dialogContext).pop(true),
                child: const Text('Publish')),
            ],
          );
        },
      ),
    );
    dialogOpen = false;

    if (saved == true) {
      try {
        final db = Supabase.instance.client;
        final user = db.auth.currentUser;
        if (user == null) throw StateError('Not signed in');
        if (kind == 'news') {
          await db.from('app_news').insert({
            'title': title.text.trim(),
            'summary': summary.text.trim(),
            'body': body.text.trim(),
            'category': category,
            'is_published': true,
            'published_at': DateTime.now().toUtc().toIso8601String(),
            'created_by': user.id,
            'audio_path': audioPath,
            'audio_duration_ms': audioDurationMs,
          });
        } else if (kind == 'announcement') {
          await db.from('community_announcements').insert({
            'title': title.text.trim(),
            'body': body.text.trim(),
            'category': category,
            'is_published': true,
            'starts_at': DateTime.now().toUtc().toIso8601String(),
            'created_by': user.id,
            'audio_path': audioPath,
            'audio_duration_ms': audioDurationMs,
          });
        } else {
          await db.from('community_events').insert({
            'title': title.text.trim(),
            'description': body.text.trim(),
            'venue': venue.text.trim(),
            'location': location.text.trim(),
            'organizer': organizer.text.trim(),
            'starts_at': startsAt.toUtc().toIso8601String(),
            'status': 'published',
            'created_by': user.id,
          });
        }
        _message('Published successfully.');
        _refresh();
      } catch (_) {
        if (audioPath != null) {
          try { await Supabase.instance.client.storage.from('voice-notes').remove([audioPath!]); } catch (_) {}
        }
        _message('Publishing failed. Check the fields and your admin permissions.');
      }
    } else if (audioPath != null) {
      try { await Supabase.instance.client.storage.from('voice-notes').remove([audioPath!]); } catch (_) {}
    }

    title.dispose();
    summary.dispose();
    body.dispose();
    venue.dispose();
    location.dispose();
    organizer.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_AdminData>(
    future: _data,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (snapshot.hasError) {
        return Scaffold(appBar: AppBar(title: const Text('Admin console')),
          body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Could not load the admin workspace.'),
            TextButton(onPressed: _refresh, child: const Text('Retry')),
          ])));
      }
      final data = snapshot.data ?? const _AdminData(allowed: false);
      if (!data.allowed) {
        return Scaffold(appBar: AppBar(title: const Text('Admin console')),
          body: const Center(child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('This workspace is available to active Bakenye administrators only.',
              textAlign: TextAlign.center))));
      }
      return Scaffold(
        appBar: AppBar(
          title: const Text('Admin console'),
          actions: [IconButton(onPressed: _refresh,
            tooltip: 'Refresh', icon: const Icon(Icons.refresh_rounded))],
          bottom: TabBar(isScrollable: true, controller: _tabs, tabs: const [
            Tab(text: 'Moderation', icon: Icon(Icons.shield_outlined)),
            Tab(text: 'Group requests', icon: Icon(Icons.group_add_outlined)),
            Tab(text: 'Publishing', icon: Icon(Icons.publish_rounded)),
            Tab(text: 'Videos', icon: Icon(Icons.video_library_outlined)),
            Tab(text: 'Documents', icon: Icon(Icons.description_outlined)),
            Tab(text: 'Media', icon: Icon(Icons.perm_media_outlined)),
            Tab(text: 'Learning', icon: Icon(Icons.school_outlined)),
          ]),
        ),
        body: TabBarView(controller: _tabs, children: [
          _moderationTab(data),
          const AdminGroupRequestsPage(),
          _publishingTab(data),
          _videoModerationTab(data),
          _documentModerationTab(data),
          const AdminMediaManagerPage(),
          const AdminLearningStudioPage(),
        ]),
      );
    },
  );

  Widget _videoModerationTab(_AdminData data) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Text('Video clips awaiting review · ${data.videos.length}',
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      if (data.videos.isEmpty)
        const _AdminEmpty('No video clips are waiting for review.'),
      for (final clip in data.videos)
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(clip['title']?.toString() ?? 'Untitled clip',
              style: const TextStyle(fontWeight: FontWeight.bold)),
            if ((clip['caption'] ?? '').toString().isNotEmpty)
              Text(clip['caption'].toString()),
            Text('Permission confirmed: ${clip['permission_confirmed'] == true ? 'Yes' : 'No'}'),
            const SizedBox(height: 10),
            FutureBuilder<String>(
              future: Supabase.instance.client.storage.from('community-videos')
                .createSignedUrl(clip['storage_path'].toString(), 900),
              builder: (context, snapshot) {
                if (snapshot.hasError) return const Text('Preview unavailable.');
                if (!snapshot.hasData) return const LinearProgressIndicator();
                return _AdminClipPreview(url: snapshot.data!);
              },
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: OutlinedButton.icon(
                onPressed: () => _reviewVideo(clip['id'].toString(), false),
                icon: const Icon(Icons.close_rounded), label: const Text('Reject'))),
              const SizedBox(width: 8),
              Expanded(child: FilledButton.icon(
                onPressed: () => _reviewVideo(clip['id'].toString(), true),
                icon: const Icon(Icons.check_rounded), label: const Text('Approve & publish'))),
            ]),
          ],
        ))),
    ],
  );

  Widget _documentModerationTab(_AdminData data) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Text('Documents awaiting review · ${data.documents.length}',
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      if (data.documents.isEmpty)
        const _AdminEmpty('No community documents are waiting for review.'),
      for (final document in data.documents)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(document['title']?.toString() ?? 'Untitled document',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 4),
                Text('Contributor: ${document['contributor_display_name'] ?? 'Bakenye member'}'),
                Text('File: ${document['file_name'] ?? ''}'),
                Text('Format: ${document['mime_type'] == 'application/pdf' ? 'PDF' : 'Word document'} · ${((document['file_size'] as num?)?.toInt() ?? 0) ~/ 1024} KB'),
                Text('Sharing permission confirmed: ${document['permission_confirmed'] == true ? 'Yes' : 'No'}'),
                if ((document['description'] ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(document['description'].toString()),
                ],
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => CommunityDocumentReaderPage(document: document),
                      ),
                    ),
                    icon: const Icon(Icons.visibility_outlined),
                    label: const Text('Preview document'),
                  ),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: OutlinedButton.icon(
                    onPressed: () => _reviewDocument(document['id'].toString(), false),
                    icon: const Icon(Icons.close_rounded),
                    label: const Text('Reject'),
                  )),
                  const SizedBox(width: 8),
                  Expanded(child: FilledButton.icon(
                    onPressed: () => _reviewDocument(document['id'].toString(), true),
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Approve & publish'),
                  )),
                ]),
              ],
            ),
          ),
        ),
    ],
  );

  List<Widget> _attachmentPreviews(Map<String, dynamic> submission) {
    final raw = submission['media_paths'];
    final paths = raw is List
        ? raw.map((value) => value.toString()).where((value) => value.isNotEmpty).toList()
        : <String>[];
    if (paths.isEmpty && (submission['media_path']?.toString() ?? '').isNotEmpty) {
      paths.add(submission['media_path'].toString());
    }
    return [
      for (final path in paths)
        FutureBuilder<String>(
          future: Supabase.instance.client.storage.from('cultural-media')
              .createSignedUrl(path, 900),
          builder: (context, snapshot) {
            if (!snapshot.hasData) return const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator());
            final extension = path.split('.').last.toLowerCase();
            if (['jpg','jpeg','png','webp'].contains(extension)) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(snapshot.data!, height: 180, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Text('Attached image unavailable.')),
                ),
              );
            }
            if (['mp3','m4a','wav','ogg'].contains(extension)) {
              return _AdminAudioPreview(url: snapshot.data!);
            }
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('Private attachment: ${extension.toUpperCase()}'),
            );
          },
        ),
    ];
  }

  Widget _moderationTab(_AdminData data) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Text('Cultural contributions · ${data.culturalSubmissions.length}',
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      if (data.culturalSubmissions.isEmpty)
        const _AdminEmpty('No cultural contributions are waiting for review.'),
      for (final submission in data.culturalSubmissions)
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(submission['title']?.toString() ?? 'Untitled contribution',
              style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text('Collection: ${(submission['collection_key'] ?? 'community_stories').toString().replaceAll('_', ' ')}'),
            Text('Visibility: ${(submission['access_level'] ?? 'community').toString()}'),
            Text('Submitted role (self-described): ${(submission['contributor_role'] ?? 'not provided').toString().replaceAll('_', ' ')}'),
            const SizedBox(height: 8),
            Text(submission['content']?.toString() ?? ''),
            ..._attachmentPreviews(submission),
            if ((submission['source_attribution'] ?? '').toString().isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 6),
                child: Text('Source: ${submission['source_attribution']}')),
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: [
              FilledButton(onPressed: () => _reviewCulturalSubmission(submission, true),
                child: const Text('Approve & publish')),
              OutlinedButton(onPressed: () => _reviewCulturalSubmission(submission, false),
                child: const Text('Reject')),
            ]),
          ],
        ))),
      const SizedBox(height: 22),
      Text('Contributor verification requests · ${data.verificationRequests.length}',
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      if (data.verificationRequests.isEmpty)
        const _AdminEmpty('No contributor verification requests are waiting.'),
      for (final request in data.verificationRequests)
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(request['display_name']?.toString() ?? 'Contributor',
              style: const TextStyle(fontWeight: FontWeight.bold)),
            Text((request['contributor_role'] ?? '').toString().replaceAll('_', ' ')),
            const SizedBox(height: 8),
            Text(request['experience_summary']?.toString() ?? ''),
            if ((request['community_references'] ?? '').toString().isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 6),
                child: Text('References: ${request['community_references']}')),
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: [
              FilledButton(onPressed: () => _reviewVerification(
                request['id'].toString(), 'verified'),
                child: const Text('Verify contributor')),
              OutlinedButton(onPressed: () => _reviewVerification(
                request['id'].toString(), 'rejected'),
                child: const Text('Reject request')),
            ]),
          ],
        ))),
      const SizedBox(height: 22),
      Text('Pending posts · ${data.posts.length}',
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      if (data.posts.isEmpty) const _AdminEmpty(
        'No community posts are waiting for review.'),
      for (final post in data.posts)
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text((post['title']?.toString().isNotEmpty == true)
                ? post['title'].toString() : 'Community post',
              style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(post['body']?.toString() ?? ''),
            if (post['audio_path'] != null) VoiceNotePlayer(storagePath: post['audio_path'].toString(), durationMs: (post['audio_duration_ms'] as num?)?.toInt() ?? 0),
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: [
              FilledButton(onPressed: () => _moderatePost(
                post['id'].toString(), 'approved'), child: const Text('Approve')),
              OutlinedButton(onPressed: () => _moderatePost(
                post['id'].toString(), 'rejected'), child: const Text('Reject')),
              TextButton(onPressed: () => _moderatePost(
                post['id'].toString(), 'hidden'), child: const Text('Hide')),
            ]),
          ],
        ))),
      const SizedBox(height: 22),
      Text('Open reports · ${data.reports.length}',
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      if (data.reports.isEmpty) const _AdminEmpty(
        'There are no unresolved community reports.'),
      for (final report in data.reports)
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text((report['reason'] ?? 'other').toString().replaceAll('_', ' ').toUpperCase(),
              style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 5),
            Text(report['details']?.toString().isNotEmpty == true
                ? report['details'].toString() : 'No additional details supplied.'),
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: [
              OutlinedButton(onPressed: () => _resolveReport(
                report['id'].toString(), 'under_review'),
                child: const Text('Review')),
              FilledButton.tonal(onPressed: () => _resolveReport(
                report['id'].toString(), 'resolved'),
                child: const Text('Resolve')),
              TextButton(onPressed: () => _resolveReport(
                report['id'].toString(), 'dismissed'),
                child: const Text('Dismiss')),
            ]),
          ],
        ))),
      const SizedBox(height: 16),
      const _AdminEmpty('Moderation actions are enforced by Supabase row-level security. Only active admin and super-admin accounts can approve or reject posts and resolve reports.'),
    ],
  );

  Widget _publishingTab(_AdminData data) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text('Publish to Bakenye',
        style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
      const SizedBox(height: 6),
      const Text('Only publish information that has been checked and approved by the responsible Bakenye team.'),
      const SizedBox(height: 14),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(onPressed: () => _publish('news'),
          icon: const Icon(Icons.newspaper_outlined), label: const Text('News article')),
        FilledButton.tonalIcon(onPressed: () => _publish('announcement'),
          icon: const Icon(Icons.campaign_outlined), label: const Text('Announcement')),
        FilledButton.tonalIcon(onPressed: () => _publish('event'),
          icon: const Icon(Icons.event_outlined), label: const Text('Event')),
      ]),
      const SizedBox(height: 22),
      _AdminListSection(title: 'Recent news', items: data.news,
        statusKey: 'is_published'),
      _AdminListSection(title: 'Recent announcements', items: data.announcements,
        statusKey: 'is_published'),
      _AdminListSection(title: 'Recent events', items: data.events,
        statusKey: 'status'),
    ],
  );
}

class _AdminData {
  const _AdminData({
    required this.allowed,
    this.culturalSubmissions = const [],
    this.posts = const [],
    this.reports = const [],
    this.news = const [],
    this.announcements = const [],
    this.events = const [],
    this.verificationRequests = const [],
    this.videos = const [],
    this.documents = const [],
  });
  final bool allowed;
  final List<Map<String, dynamic>> culturalSubmissions;
  final List<Map<String, dynamic>> posts;
  final List<Map<String, dynamic>> reports;
  final List<Map<String, dynamic>> news;
  final List<Map<String, dynamic>> announcements;
  final List<Map<String, dynamic>> events;
  final List<Map<String, dynamic>> verificationRequests;
  final List<Map<String, dynamic>> videos;
  final List<Map<String, dynamic>> documents;
}

class _AdminEmpty extends StatelessWidget {
  const _AdminEmpty(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(padding: const EdgeInsets.all(14),
      child: Text(message, style: const TextStyle(height: 1.45))));
}

class _AdminListSection extends StatelessWidget {
  const _AdminListSection({
    required this.title, required this.items, required this.statusKey,
  });
  final String title;
  final List<Map<String, dynamic>> items;
  final String statusKey;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      if (items.isEmpty) const _AdminEmpty('Nothing published yet.'),
      for (final item in items)
        Card(child: ListTile(
          title: Text(item['title']?.toString() ?? ''),
          subtitle: Text(statusKey == 'is_published'
              ? ((item[statusKey] == true) ? 'Published' : 'Draft')
              : (item[statusKey]?.toString() ?? 'Draft')),
        )),
      const SizedBox(height: 18),
    ],
  );
}

class _AdminAudioPreview extends StatefulWidget {
  const _AdminAudioPreview({required this.url});
  final String url;

  @override
  State<_AdminAudioPreview> createState() => _AdminAudioPreviewState();
}

class _AdminAudioPreviewState extends State<_AdminAudioPreview> {
  final AudioPlayer _player = AudioPlayer();
  late final StreamSubscription<void> _completion;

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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('The attached recording could not be played.')));
      }
    }
  }

  @override
  void dispose() {
    _completion.cancel();
    unawaited(_player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: const Icon(Icons.headphones_rounded),
      title: const Text('Listen to submitted recording'),
      subtitle: const Text('Private audio · temporary review access'),
      trailing: IconButton(
        tooltip: _playing ? 'Pause recording' : 'Play recording',
        onPressed: _toggle,
        icon: Icon(_playing ? Icons.pause_circle : Icons.play_circle, size: 30),
      ),
    ),
  );
}

class _AdminClipPreview extends StatefulWidget {
  const _AdminClipPreview({required this.url});
  final String url;
  @override
  State<_AdminClipPreview> createState() => _AdminClipPreviewState();
}

class _AdminClipPreviewState extends State<_AdminClipPreview> {
  late final VideoPlayerController _controller;
  late final Future<void> _ready;
  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _ready = _controller.initialize();
  }
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _ready,
    builder: (context, snapshot) {
      if (snapshot.hasError) return const Text('Video preview failed to load.');
      if (!_controller.value.isInitialized) return const LinearProgressIndicator();
      return Column(children: [
        AspectRatio(aspectRatio: _controller.value.aspectRatio,
          child: VideoPlayer(_controller)),
        Align(alignment: Alignment.centerRight, child: IconButton(
          tooltip: _controller.value.isPlaying ? 'Pause preview' : 'Play preview',
          onPressed: () {
            if (_controller.value.isPlaying) _controller.pause();
            else _controller.play();
            setState(() {});
          },
          icon: Icon(_controller.value.isPlaying ? Icons.pause_circle : Icons.play_circle),
        )),
      ]);
    },
  );
}

import 'demo_preview.dart';
import 'social_hub_page.dart';
import '../widgets/voice_note_widgets.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CommunityPage extends StatefulWidget {
  const CommunityPage({super.key, required this.supabaseConfigured, this.onOpenMusic, this.onOpenVideos, this.onOpenLibrary, this.onOpenNews, this.onOpenSection});
  final bool supabaseConfigured;
  final VoidCallback? onOpenMusic;
  final VoidCallback? onOpenVideos;
  final VoidCallback? onOpenLibrary;
  final VoidCallback? onOpenNews;
  final ValueChanged<int>? onOpenSection;
  @override
  State<CommunityPage> createState() => _CommunityPageState();
}

class _CommunityPageState extends State<CommunityPage> {
  late Future<_Feed> _feed;
  @override
  void initState() { super.initState(); _feed = _load(); }

  @override
  void didUpdateWidget(covariant CommunityPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.supabaseConfigured && widget.supabaseConfigured) {
      setState(() => _feed = _load());
    }
  }

  Future<_Feed> _load() async {
    if (!widget.supabaseConfigured) return const _Feed();
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    final results = await Future.wait<dynamic>([
      db.from('community_announcements').select('id,title,body,category,starts_at,audio_path,audio_duration_ms')
        .eq('is_published', true).order('starts_at', ascending: false).limit(10),
      db.from('community_events').select('id,title,description,venue,location,starts_at,organizer')
        .eq('status', 'published').order('starts_at').limit(20),
      if (user != null)
        db.from('community_posts').select('id,title,body,category,created_at,moderation_status,author_id,audio_path,audio_duration_ms')
          .inFilter('moderation_status', ['approved', 'pending'])
          .order('created_at', ascending: false).limit(30)
      else
        Future.value(<Map<String, dynamic>>[]),
    ]);
    List<Map<String, dynamic>> rows(int index) => (results[index] as List)
        .map((row) => Map<String, dynamic>.from(row as Map)).toList();
    return _Feed(
      announcements: rows(0),
      events: rows(1),
      posts: rows(2),
    );
  }

  void _refresh() => setState(() => _feed = _load());
  void _message(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _newPost() async {
    if (!widget.supabaseConfigured || Supabase.instance.client.auth.currentUser == null) {
      _message('Sign in from Profile to join community discussions.'); return;
    }
    final title = TextEditingController();
    final body = TextEditingController();
    String category = 'discussion';
    String? audioPath;
    int? audioDurationMs;
    bool audioUploading = false;
    var dialogOpen = true;
    final accepted = await showDialog<bool>(context: context, barrierDismissible: false, builder: (dialogContext) =>
      StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
        title: const Text('Start a discussion'),
        content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: title, maxLength: 160, decoration: const InputDecoration(labelText: 'Title (optional)')),
          DropdownButtonFormField<String>(value: category, decoration: const InputDecoration(labelText: 'Topic'), items: const [
            DropdownMenuItem(value: 'discussion', child: Text('General discussion')),
            DropdownMenuItem(value: 'language', child: Text('Lukenye language')),
            DropdownMenuItem(value: 'heritage', child: Text('Culture & heritage')),
            DropdownMenuItem(value: 'diaspora', child: Text('Diaspora connections')),
            DropdownMenuItem(value: 'question', child: Text('Ask the community')),
          ], onChanged: (v) => setDialogState(() => category = v ?? category)),
          TextField(controller: body, minLines: 4, maxLines: 7, maxLength: 4000,
            onChanged: (_) => setDialogState(() {}),
            decoration: const InputDecoration(labelText: 'Your post')),
          VoiceNoteComposer(
            onUploadingChanged: (value) {
              if (dialogContext.mounted) setDialogState(() => audioUploading = value);
            },
            onUploaded: (path, durationMs) async {
              if (!dialogOpen || !dialogContext.mounted) throw StateError('Post dialog was closed.');
              setDialogState(() { audioPath = path; audioDurationMs = durationMs; });
            },
          ),
          if (audioPath != null) const Text('Voice note attached.'),
          const Text('Posts are reviewed before publication. Member connections require consent. Do not share phone numbers, addresses or private information.',
            style: TextStyle(fontSize: 12, height: 1.4)),
        ]))),
        actions: [
          TextButton(onPressed: audioUploading ? null : () => Navigator.of(dialogContext).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: audioUploading || (body.text.trim().length < 3 && audioPath == null) ? null : () => Navigator.of(dialogContext).pop(true), child: const Text('Submit for review')),
        ],
      )));
    dialogOpen = false;
    if (accepted == true) {
      try {
        final user = Supabase.instance.client.auth.currentUser!;
        await Supabase.instance.client.from('community_posts').insert({
          'author_id': user.id, 'title': title.text.trim(), 'body': body.text.trim(),
          'category': category, 'moderation_status': 'pending',
          'audio_path': audioPath, 'audio_duration_ms': audioDurationMs,
        });
        _message('Post submitted. It will appear after moderator approval.');
        _refresh();
      } catch (_) {
        if (audioPath != null) {
          try { await Supabase.instance.client.storage.from('voice-notes').remove([audioPath!]); } catch (_) {}
        }
        _message('Post could not be submitted. Check your connection and try again.');
      }
    } else if (audioPath != null) {
      try { await Supabase.instance.client.storage.from('voice-notes').remove([audioPath!]); } catch (_) {}
    }
    title.dispose(); body.dispose();
  }

  Future<void> _report(Map<String,dynamic> post) async {
    if (!widget.supabaseConfigured || Supabase.instance.client.auth.currentUser == null) {
      _message('Sign in to report a post.'); return;
    }
    String reason = 'other';
    final detail = TextEditingController();
    final send = await showDialog<bool>(context: context, builder: (dialogContext) =>
      StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
        title: const Text('Report this post'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(value: reason, items: const [
            DropdownMenuItem(value: 'harassment', child: Text('Harassment or bullying')),
            DropdownMenuItem(value: 'hate', child: Text('Hateful content')),
            DropdownMenuItem(value: 'spam', child: Text('Spam')),
            DropdownMenuItem(value: 'misinformation', child: Text('Potentially harmful misinformation')),
            DropdownMenuItem(value: 'privacy', child: Text('Personal information')),
            DropdownMenuItem(value: 'other', child: Text('Other concern')),
          ], onChanged: (v) => setDialogState(() => reason = v ?? reason)),
          TextField(controller: detail, maxLength: 2000, maxLines: 3, decoration: const InputDecoration(labelText: 'Details (optional)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Send report')),
        ],
      )));
    if (send == true) {
      try {
        await Supabase.instance.client.from('community_reports').insert({
          'reporter_id': Supabase.instance.client.auth.currentUser!.id,
          'post_id': post['id'], 'reason': reason, 'details': detail.text.trim(),
        });
        _message('Report sent to the moderation team.');
      } catch (_) { _message('This post may already have been reported, or the report could not be sent.'); }
    }
    detail.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = widget.supabaseConfigured && Supabase.instance.client.auth.currentUser != null;
    final colors = Theme.of(context).colorScheme;
    return ListView(key: const ValueKey('community-scroll'), padding: const EdgeInsets.fromLTRB(20,14,20,28), children: [
      Container(padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('BAKENYE COMMUNITY', style: TextStyle(color: colors.onPrimaryContainer, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.3)),
          const SizedBox(height: 10),
          Text('Stay connected across generations.', style: TextStyle(color: colors.onPrimaryContainer, fontSize: 24, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('A moderated space for verified adult members aged 18 and over, cultural leaders and Bakenye living away from home.', style: TextStyle(color: colors.onPrimaryContainer, height: 1.5)),
        ])),
      if (signedIn) ...[
        Card(child: ListTile(
          leading: const Icon(Icons.people_outline),
          title: const Text('Member social hub'),
          subtitle: const Text('Discover adult members, manage message requests and join groups'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => SocialHubPage(supabaseConfigured: widget.supabaseConfigured, onOpenSection: widget.onOpenSection),
          )),
        )),
        const SizedBox(height: 12),
      ],
      Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Community spaces', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        ListTile(leading: const Icon(Icons.library_music_outlined), title: const Text('Lukenye Music'), subtitle: const Text('Open the shared music collection'), trailing: const Icon(Icons.chevron_right), onTap: widget.onOpenMusic),
        ListTile(leading: const Icon(Icons.video_library_outlined), title: const Text('Bakenye Clips'), subtitle: const Text('Watch approved community videos'), trailing: const Icon(Icons.chevron_right), onTap: widget.onOpenVideos),
        ListTile(leading: const Icon(Icons.folder_copy_outlined), title: const Text('Community Archive'), subtitle: const Text('Browse and contribute documents'), trailing: const Icon(Icons.chevron_right), onTap: widget.onOpenLibrary),
        ListTile(leading: const Icon(Icons.newspaper_outlined), title: const Text('Bakenye News'), subtitle: const Text('Read official updates'), trailing: const Icon(Icons.chevron_right), onTap: widget.onOpenNews),
      ]))),
      const SizedBox(height: 12),
      Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
        Text('Community safety', style: TextStyle(fontWeight: FontWeight.bold)),
        SizedBox(height: 5),
        Text('Member connections require consent. Posts are reviewed before publication. Report harmful content, protect personal information and treat other adult members respectfully. Do not share phone numbers, home addresses, private images or other identifying information.', style: TextStyle(height: 1.45)),
      ]))),
      const SizedBox(height: 18),
      Row(children: [
        const Expanded(child: Text('Community announcements', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold))),
        IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh_rounded)),
      ]),
      const DemoPreview(section: 'Community'),
      FutureBuilder<_Feed>(future: _feed, builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()));
        if (snapshot.hasError) return _Empty(text: 'Community updates are unavailable. Check your connection and retry.', action: TextButton(onPressed: _refresh, child: const Text('Retry')));
        final feed = snapshot.data ?? const _Feed();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (feed.announcements.isEmpty) const _Empty(text: 'No current announcements. Admin-published updates will appear here.')
          else for (final a in feed.announcements) Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.campaign_rounded), title: Text(a['title']?.toString() ?? ''), subtitle: Text(a['body']?.toString() ?? '')), if (a['audio_path'] != null) VoiceNotePlayer(storagePath: a['audio_path'].toString(), durationMs: (a['audio_duration_ms'] as num?)?.toInt() ?? 0)]))),
          const SizedBox(height: 18),
          const Text('Cultural events', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (feed.events.isEmpty) const _Empty(text: 'No events have been published yet. Workshops, gatherings and cultural programmes will appear here.')
          else for (final e in feed.events) Card(child: ListTile(
            leading: const Icon(Icons.event_available_rounded), title: Text(e['title']?.toString() ?? ''),
            subtitle: Text([e['description']?.toString() ?? '', e['venue']?.toString() ?? '', e['location']?.toString() ?? '', e['starts_at']?.toString() ?? ''].where((s) => s.isNotEmpty).join('\n')),
          )),
          const SizedBox(height: 18),
          Row(children: [
            const Expanded(child: Text('Community discussions', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold))),
            FilledButton.tonalIcon(onPressed: _newPost, icon: const Icon(Icons.add_comment_outlined), label: const Text('Post')),
          ]),
          if (!signedIn) const _Empty(text: 'Sign in from Profile to read approved discussions, submit a post and report content.')
          else if (feed.posts.isEmpty) const _Empty(text: 'No approved discussions yet. New posts are held for moderation before they appear.')
          else for (final p in feed.posts) Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text((p['title']?.toString().isNotEmpty == true) ? p['title'].toString() : (p['category'] ?? 'Community discussion').toString().replaceAll('_',' '), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
              if (p['moderation_status'] == 'pending') const Chip(label: Text('Awaiting review')),
            ]),
            const SizedBox(height: 6), Text(p['body']?.toString() ?? '', style: const TextStyle(height: 1.5)),
            if (p['audio_path'] != null) VoiceNotePlayer(storagePath: p['audio_path'].toString(), durationMs: (p['audio_duration_ms'] as num?)?.toInt() ?? 0),
            if (p['moderation_status'] == 'approved')
              Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => _report(p), icon: const Icon(Icons.flag_outlined, size: 18), label: const Text('Report'))),
          ]))),
        ]);
      }),
      const SizedBox(height: 8),
      Text(signedIn ? 'Your pending posts are visible only to you and moderators until approved.' : 'Community discussion is available to signed-in members only.',
        style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
    ]);
  }
}

class _Feed {
  const _Feed({this.announcements = const [], this.events = const [], this.posts = const []});
  final List<Map<String,dynamic>> announcements;
  final List<Map<String,dynamic>> events;
  final List<Map<String,dynamic>> posts;
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text, this.action});
  final String text; final Widget? action;
  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(15), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(text, style: const TextStyle(height: 1.5)),
    if (action != null) Align(alignment: Alignment.centerRight, child: action!),
  ])));
}

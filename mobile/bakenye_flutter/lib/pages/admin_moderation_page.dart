import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_publishing_page.dart';

class AdminModerationPage extends StatefulWidget {
  const AdminModerationPage({super.key});

  @override
  State<AdminModerationPage> createState() => _AdminModerationPageState();
}

class _AdminModerationPageState extends State<AdminModerationPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  late Future<bool> _access;
  bool _busy = false;

  SupabaseClient get _db => Supabase.instance.client;
  String? get _userId => _db.auth.currentUser?.id;

  @override
  void initState() {
    super.initState();
    _access = _checkAccess();
  }

  Future<bool> _checkAccess() async {
    final id = _userId;
    if (id == null) return false;
    final row = await _db.from('profiles').select('role').eq('id', id).maybeSingle();
    final role = row?['role']?.toString();
    return role == 'admin' || role == 'super_admin';
  }

  Future<List<Map<String, dynamic>>> _load(String table, String columns,
      {String? statusColumn, String? status, String order = 'created_at'}) async {
    dynamic query = _db.from(table).select(columns);
    if (statusColumn != null && status != null) {
      query = query.eq(statusColumn, status);
    }
    final rows = await query.order(order, ascending: false).limit(50);
    return rows.map<Map<String, dynamic>>((row) => Map<String, dynamic>.from(row)).toList();
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _moderatePost(Map<String, dynamic> post, String status) async {
    setState(() => _busy = true);
    try {
      await _db.from('community_posts').update({
        'moderation_status': status,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', post['id']);
      _notice(status == 'approved' ? 'Post approved and published.' : 'Post declined.');
      setState(() {});
    } catch (_) {
      _notice('Could not update this post. Check permissions and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resolveReport(Map<String, dynamic> report) async {
    final note = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Resolve report'),
        content: TextField(
          controller: note,
          maxLength: 1000,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Moderator action / resolution note',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Mark resolved')),
        ],
      ),
    );
    if (accepted != true) {
      note.dispose();
      return;
    }
    setState(() => _busy = true);
    try {
      await _db.from('community_reports').update({
        'status': 'resolved',
        'reviewed_by': _userId,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
        'resolution_note': note.text.trim(),
      }).eq('id', report['id']);
      _notice('Report marked as resolved.');
      setState(() {});
    } catch (_) {
      _notice('Could not resolve this report.');
    } finally {
      note.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reviewSubmission(
      Map<String, dynamic> submission, bool publish) async {
    final note = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(publish ? 'Approve cultural submission' : 'Decline submission'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Before approval, verify the contributor, source attribution, '
              'cultural accuracy and permission to publish. Contributor roles '
              'are self-described and are not independently verified.',
              style: TextStyle(height: 1.45),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: note,
              maxLength: 1000,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Review note (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(publish ? 'Approve & publish' : 'Decline'),
          ),
        ],
      ),
    );
    if (accepted != true) {
      note.dispose();
      return;
    }

    setState(() => _busy = true);
    try {
      if (publish) {
        await _db.from('cultural_records').insert({
          'record_type': submission['submission_type'] == 'audio_recording'
              ? 'archive_item'
              : submission['submission_type'],
          'title': submission['title'],
          'summary': '',
          'body': submission['content'],
          'language_code': 'en',
          'contributor_display_name': submission['contributor_display_name'],
          'contributor_role': submission['contributor_role'],
          'source_attribution': submission['source_attribution'] ?? '',
          'source_reference': note.text.trim(),
          'permission_confirmed': submission['permission_confirmed'] == true,
          'access_level': 'public',
          'review_status': 'approved',
          'is_published': true,
          'audio_url': submission['audio_url'],
          'media_url': submission['media_url'],
          'created_by': submission['submitted_by'],
          'published_by': _userId,
          'published_at': DateTime.now().toUtc().toIso8601String(),
        });
      }
      await _db.from('cultural_submissions').update({
        'review_status': publish ? 'approved' : 'rejected',
        'reviewer_note': note.text.trim(),
        'reviewed_by': _userId,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', submission['id']);
      _notice(publish
          ? 'Submission approved and added to the public archive.'
          : 'Submission declined.');
      setState(() {});
    } catch (_) {
      _notice('Review failed. No success was recorded; check the record and retry.');
    } finally {
      note.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Admin moderation'),
      actions: [
        IconButton(
          tooltip: 'Editorial publishing',
          icon: const Icon(Icons.campaign_outlined),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const AdminPublishingPage()),
          ),
        ),
      ],
      bottom: TabBar(
        controller: _tabs,
        isScrollable: true,
        tabs: const [
          Tab(text: 'Cultural submissions'),
          Tab(text: 'Community posts'),
          Tab(text: 'Reports'),
        ],
      ),
    ),
    body: FutureBuilder<bool>(
      future: _access,
      builder: (context, access) {
        if (access.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (access.hasError || access.data != true) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('Admin access is restricted. Sign in with an authorized admin account.'),
            ),
          );
        }
        return TabBarView(
          controller: _tabs,
          children: [
            _Queue(
              future: _load('cultural_submissions',
                'id,title,content,submission_type,contributor_display_name,contributor_role,source_attribution,permission_confirmed,submitted_by,created_at,audio_url,media_url',
                statusColumn: 'review_status', status: 'pending'),
              empty: 'No cultural submissions are waiting for review.',
              busy: _busy,
              itemBuilder: (item) => _SubmissionCard(
                item: item,
                busy: _busy,
                onApprove: () => _reviewSubmission(item, true),
                onDecline: () => _reviewSubmission(item, false),
              ),
            ),
            _Queue(
              future: _load('community_posts',
                'id,title,body,category,author_id,created_at',
                statusColumn: 'moderation_status', status: 'pending'),
              empty: 'No community posts are waiting for review.',
              busy: _busy,
              itemBuilder: (item) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item['title']?.toString().isNotEmpty == true
                          ? item['title'].toString() : 'Community post',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                      const SizedBox(height: 8),
                      Text(item['body']?.toString() ?? '', style: const TextStyle(height: 1.5)),
                      const SizedBox(height: 12),
                      Wrap(spacing: 8, children: [
                        FilledButton(
                          onPressed: _busy ? null : () => _moderatePost(item, 'approved'),
                          child: const Text('Approve'),
                        ),
                        OutlinedButton(
                          onPressed: _busy ? null : () => _moderatePost(item, 'rejected'),
                          child: const Text('Decline'),
                        ),
                      ]),
                    ],
                  ),
                ),
              ),
            ),
            _Queue(
              future: _load('community_reports',
                'id,post_id,reporter_id,reason,details,status,created_at',
                statusColumn: 'status', status: 'open'),
              empty: 'There are no open community reports.',
              busy: _busy,
              itemBuilder: (item) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Report: ${item['reason']}',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      Text(item['details']?.toString().isNotEmpty == true
                          ? item['details'].toString() : 'No additional details supplied.'),
                      const SizedBox(height: 8),
                      Text('Post ID: ${item['post_id']}',
                          style: Theme.of(context).textTheme.bodySmall),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.tonal(
                          onPressed: _busy ? null : () => _resolveReport(item),
                          child: const Text('Resolve report'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _SubmissionCard extends StatelessWidget {
  const _SubmissionCard({
    required this.item,
    required this.busy,
    required this.onApprove,
    required this.onDecline,
  });
  final Map<String, dynamic> item;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item['title']?.toString() ?? '',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          const SizedBox(height: 5),
          Text('${item['submission_type']} · ${item['contributor_role'] ?? 'role not supplied'}'),
          const SizedBox(height: 8),
          Text(item['content']?.toString() ?? '', maxLines: 8, overflow: TextOverflow.ellipsis,
              style: const TextStyle(height: 1.5)),
          const SizedBox(height: 8),
          Text('Contributor: ${item['contributor_display_name'] ?? 'Not supplied'}'),
          Text('Source: ${item['source_attribution'] ?? 'Not supplied'}'),
          Text('Permission declaration: ${item['permission_confirmed'] == true ? 'Yes' : 'No'}'),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            FilledButton(
              onPressed: busy || item['permission_confirmed'] != true ? null : onApprove,
              child: const Text('Approve & publish'),
            ),
            OutlinedButton(onPressed: busy ? null : onDecline,
                child: const Text('Decline')),
          ]),
        ],
      ),
    ),
  );
}

class _Queue extends StatelessWidget {
  const _Queue({
    required this.future,
    required this.empty,
    required this.itemBuilder,
    required this.busy,
  });
  final Future<List<Map<String, dynamic>>> future;
  final String empty;
  final Widget Function(Map<String, dynamic>) itemBuilder;
  final bool busy;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      FutureBuilder<List<Map<String, dynamic>>>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load this moderation queue.'));
          }
          final items = snapshot.data ?? [];
          if (items.isEmpty) return Center(child: Padding(
            padding: const EdgeInsets.all(24), child: Text(empty, textAlign: TextAlign.center)));
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, index) => itemBuilder(items[index]),
          );
        },
      ),
      if (busy) const Align(
        alignment: Alignment.topCenter,
        child: LinearProgressIndicator(),
      ),
    ],
  );
}

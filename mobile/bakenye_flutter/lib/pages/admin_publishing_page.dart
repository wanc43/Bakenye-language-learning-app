import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminPublishingPage extends StatefulWidget {
  const AdminPublishingPage({super.key});
  @override
  State<AdminPublishingPage> createState() => _AdminPublishingPageState();
}

class _AdminPublishingPageState extends State<AdminPublishingPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  late Future<bool> _access;
  bool _busy = false;
  SupabaseClient get _db => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _access = _checkAccess();
  }

  Future<bool> _checkAccess() async {
    final user = _db.auth.currentUser;
    if (user == null) return false;
    final row = await _db.from('profiles').select('role').eq('id', user.id).maybeSingle();
    return row?['role'] == 'admin' || row?['role'] == 'super_admin';
  }

  Future<List<Map<String, dynamic>>> _load(String table) async {
    final rows = await _db.from(table).select().order('created_at', ascending: false).limit(100);
    return rows.map<Map<String, dynamic>>((row) => Map<String, dynamic>.from(row)).toList();
  }

  void _notice(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  String _dateInput(dynamic value) {
    if (value == null) return '';
    final parsed = DateTime.tryParse(value.toString());
    if (parsed == null) return value.toString();
    return parsed.toUtc().toIso8601String();
  }

  Future<void> _edit(String table, [Map<String, dynamic>? item]) async {
    final news = table == 'app_news';
    final announcement = table == 'community_announcements';
    final bodyField = news || announcement ? 'body' : 'description';
    final title = TextEditingController(text: item?['title']?.toString() ?? '');
    final body = TextEditingController(text: item?[bodyField]?.toString() ?? '');
    final summary = TextEditingController(text: item?['summary']?.toString() ?? '');
    final start = TextEditingController(text: _dateInput(item?['starts_at']));
    final end = TextEditingController(text: _dateInput(item?['ends_at']));
    final venue = TextEditingController(text: item?['venue']?.toString() ?? '');
    final location = TextEditingController(text: item?['location']?.toString() ?? '');
    final organizer = TextEditingController(text: item?['organizer']?.toString() ?? '');
    final registration = TextEditingController(text: item?['registration_url']?.toString() ?? '');
    final categories = news
        ? ['update', 'learning', 'heritage', 'community', 'partnership']
        : announcement ? ['community', 'learning', 'heritage', 'safety'] : <String>[];
    final existingCategory = item == null ? null : item['category']?.toString();
    var category = categories.isEmpty
        ? ''
        : (categories.contains(existingCategory) ? existingCategory! : categories.first);
    var publish = false;
    if (table == 'community_events') {
      publish = item?['status']?.toString() == 'published';
    } else {
      publish = item?['is_published'] == true;
    }
    final key = GlobalKey<FormState>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(item == null ? (news ? 'Create news' : announcement ? 'Create announcement' : 'Create event') : (news ? 'Edit news' : announcement ? 'Edit announcement' : 'Edit event')),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Form(
                key: key,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextFormField(controller: title, maxLength: 180,
                    decoration: const InputDecoration(labelText: 'Title'),
                    validator: (v) => v == null || v.trim().length < 3 ? 'Title must be at least 3 characters' : null),
                  if (news) TextFormField(controller: summary, maxLength: 500,
                    decoration: const InputDecoration(labelText: 'Summary (optional)')),
                  TextFormField(controller: body, maxLines: 5, maxLength: news ? 12000 : 10000,
                    decoration: InputDecoration(labelText: news || announcement ? 'Body' : 'Description'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Content is required' : null),
                  if (categories.isNotEmpty) DropdownButtonFormField<String>(
                    value: category,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                    onChanged: (v) => setDialogState(() => category = v ?? category)),
                  if (!news && !announcement) ...[
                    TextFormField(controller: venue, decoration: const InputDecoration(labelText: 'Venue')),
                    TextFormField(controller: location, decoration: const InputDecoration(labelText: 'Location')),
                    TextFormField(controller: organizer, decoration: const InputDecoration(labelText: 'Organizer')),
                    TextFormField(controller: registration, decoration: const InputDecoration(labelText: 'Registration URL (HTTPS)'),
                      validator: (v) => v != null && v.trim().isNotEmpty && !v.trim().startsWith('https://') ? 'Use HTTPS' : null),
                  ],
                  if (!news) TextFormField(controller: start,
                    decoration: InputDecoration(labelText: announcement ? 'Start date/time (optional)' : 'Start date/time (ISO format)'),
                    validator: (v) {
                      if (!announcement && (v == null || v.trim().isEmpty)) return 'Start date/time is required';
                      if (v != null && v.trim().isNotEmpty && DateTime.tryParse(v.trim()) == null) return 'Use ISO date/time format';
                      return null;
                    }),
                  if (!news) TextFormField(controller: end,
                    decoration: const InputDecoration(labelText: 'End date/time (optional ISO format)'),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return null;
                      final finish = DateTime.tryParse(v.trim());
                      final begins = DateTime.tryParse(start.text.trim());
                      if (finish == null) return 'Use ISO date/time format';
                      if (begins != null && !finish.isAfter(begins)) return 'End must be after start';
                      return null;
                    }),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(news || announcement ? 'Publish now' : 'Publish event now'),
                    value: publish,
                    onChanged: (v) => setDialogState(() => publish = v)),
                ]),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () {
              if (key.currentState!.validate()) Navigator.pop(dialogContext, true);
            }, child: const Text('Save')),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      setState(() => _busy = true);
      try {
        final data = <String, dynamic>{'title': title.text.trim()};
        if (item == null) data['created_by'] = _db.auth.currentUser?.id;
        if (news) {
          data.addAll({
            'summary': summary.text.trim(),
            'body': body.text.trim(),
            'category': category,
            'is_published': publish,
            'published_at': publish ? (item?['published_at'] ?? DateTime.now().toUtc().toIso8601String()) : null,
          });
        } else if (announcement) {
          data.addAll({
            'body': body.text.trim(),
            'category': category,
            'is_published': publish,
            'starts_at': start.text.trim().isEmpty ? null : DateTime.parse(start.text.trim()).toUtc().toIso8601String(),
            'ends_at': end.text.trim().isEmpty ? null : DateTime.parse(end.text.trim()).toUtc().toIso8601String(),
          });
        } else {
          data.addAll({
            'description': body.text.trim(),
            'venue': venue.text.trim(),
            'location': location.text.trim(),
            'organizer': organizer.text.trim(),
            'registration_url': registration.text.trim().isEmpty ? null : registration.text.trim(),
            'starts_at': DateTime.parse(start.text.trim()).toUtc().toIso8601String(),
            'ends_at': end.text.trim().isEmpty ? null : DateTime.parse(end.text.trim()).toUtc().toIso8601String(),
            'status': publish ? 'published' : 'draft',
          });
        }
        if (item == null) {
          await _db.from(table).insert(data);
        } else {
          await _db.from(table).update(data).eq('id', item['id']);
        }
        _notice('Content saved.');
        setState(() {});
      } catch (_) {
        _notice('Could not save content. Check the fields and admin permissions.');
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }
    for (final controller in [title, body, summary, start, end, venue, location, organizer, registration]) {
      controller.dispose();
    }
  }

  Future<void> _changeStatus(String table, Map<String, dynamic> item, String action) async {
    setState(() => _busy = true);
    try {
      if (table == 'community_events') {
        await _db.from(table).update({'status': action == 'publish' ? 'published' : action == 'cancel' ? 'cancelled' : 'draft'}).eq('id', item['id']);
      } else {
        final values = <String, dynamic>{'is_published': action == 'publish'};
        if (table == 'app_news') values['published_at'] = action == 'publish'
            ? (item['published_at'] ?? DateTime.now().toUtc().toIso8601String()) : null;
        await _db.from(table).update(values).eq('id', item['id']);
      }
      _notice('Content status updated.');
      setState(() {});
    } catch (_) {
      _notice('Could not update content status.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _queue(String table, String empty, String kind) => FutureBuilder<List<Map<String, dynamic>>>(
    future: _load(table),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) return const Center(child: Text('Could not load editorial content.'));
      final rows = snapshot.data ?? [];
      if (rows.isEmpty) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(empty)));
      return ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: rows.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final item = rows[index];
          final state = table == 'community_events' ? item['status'] : (item['is_published'] == true ? 'published' : 'draft');
          return Card(child: ListTile(
            title: Text(item['title']?.toString() ?? ''),
            subtitle: Text(kind + ' · ' + state.toString()),
            trailing: PopupMenuButton<String>(
              onSelected: (action) {
                if (action == 'edit') _edit(table, item);
                else _changeStatus(table, item, action);
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: Text('Edit')),
                if (state != 'published') const PopupMenuItem(value: 'publish', child: Text('Publish')),
                if (state == 'published') const PopupMenuItem(value: 'draft', child: Text('Unpublish / draft')),
                if (table == 'community_events' && state != 'cancelled') const PopupMenuItem(value: 'cancel', child: Text('Cancel event')),
              ],
            ),
          ));
        },
      );
    },
  );

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Editorial publishing'),
      bottom: TabBar(controller: _tabs, isScrollable: true, tabs: const [
        Tab(text: 'News'), Tab(text: 'Announcements'), Tab(text: 'Events'),
      ]),
    ),
    floatingActionButton: FutureBuilder<bool>(
      future: _access,
      builder: (context, snapshot) => snapshot.data == true
          ? FloatingActionButton.extended(
              onPressed: _busy ? null : () => _edit(['app_news', 'community_announcements', 'community_events'][_tabs.index]),
              icon: const Icon(Icons.add), label: const Text('Create'))
          : const SizedBox.shrink(),
    ),
    body: FutureBuilder<bool>(
      future: _access,
      builder: (context, access) {
        if (access.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (access.hasError || access.data != true) return const Center(child: Text('Admin access is restricted.'));
        return Stack(children: [
          TabBarView(controller: _tabs, children: [
            _queue('app_news', 'No news articles yet.', 'News'),
            _queue('community_announcements', 'No announcements yet.', 'Announcement'),
            _queue('community_events', 'No events yet.', 'Event'),
          ]),
          if (_busy) const Align(alignment: Alignment.topCenter, child: LinearProgressIndicator()),
        ]);
      },
    ),
  );
}

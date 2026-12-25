import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/published_admin_media_section.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key, required this.supabaseConfigured});
  final bool supabaseConfigured;
  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  late Future<List<Map<String, dynamic>>> _items;

  @override
  void initState() {
    super.initState();
    _items = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    if (!widget.supabaseConfigured) return [];
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return [];
    final rows = await Supabase.instance.client
        .from('app_notifications')
        .select('id,notification_type,title,body,entity_id,is_read,created_at')
        .eq('user_id', user.id)
        .order('created_at', ascending: false)
        .limit(100);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> _markRead(Map<String, dynamic> item) async {
    if (!widget.supabaseConfigured) return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null || item['is_read'] == true) return;
    await Supabase.instance.client.from('app_notifications')
        .update({'is_read': true})
        .eq('id', item['id'])
        .eq('user_id', user.id);
    if (mounted) setState(() => _items = _load());
  }

  Future<void> _open(Map<String, dynamic> item) async {
    final id = item['entity_id']?.toString();
    if (item['notification_type'] == 'admin_media_published' && id != null) {
      // Mark read before navigation; a failed write must not block opening.
      try {
        await _markRead(item);
      } catch (_) {}
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => PublishedAdminMediaPage(assetId: id),
      ));
    } else {
      await _markRead(item);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Notifications')),
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: _items,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Notifications could not be loaded.'),
            TextButton(onPressed: () => setState(() => _items = _load()), child: const Text('Retry')),
          ]));
        }
        final items = snapshot.data ?? [];
        if (items.isEmpty) return Center(child: Text(widget.supabaseConfigured ? 'No notifications yet.' : 'Notifications are unavailable until Supabase is configured.'));
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];
            return Card(
              child: ListTile(
                leading: Icon(item['is_read'] == true ? Icons.notifications_none : Icons.notifications_active_outlined),
                title: Text(item['title']?.toString() ?? 'Bakenye update'),
                subtitle: Text(item['body']?.toString() ?? ''),
                trailing: item['is_read'] == true ? null : const Icon(Icons.circle, size: 9, color: Colors.blue),
                onTap: () => _open(item),
              ),
            );
          },
        );
      },
    ),
  );
}

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key, required this.supabaseConfigured, this.onOpenSection});
  final bool supabaseConfigured;
  final ValueChanged<int>? onOpenSection;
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

  int? _destinationFor(Map<String, dynamic> item) {
    final type = (item['notification_type'] ?? '').toString().toLowerCase();
    if (type.contains('lesson') || type.contains('course') || type.contains('exercise') || type.contains('learning') || type.contains('pronunciation')) return 1;
    if (type.contains('news') || type.contains('announcement')) return 5;
    if (type.contains('community') || type.contains('post') || type.contains('comment') || type.contains('message')) return 4;
    if (type.contains('video') || type.contains('clip')) return 3;
    if (type.contains('archive') || type.contains('document') || type.contains('cultural')) return 7;
    if (type.contains('music') || type.contains('audio')) return 6;
    if (type.contains('explore') || type.contains('heritage')) return 2;
    return null;
  }

  Future<void> _openNotification(Map<String, dynamic> item) async {
    try {
      await _markRead(item);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update the read status. Opening the notification anyway.')),
        );
      }
    }
    if (!mounted) return;
    final destination = _destinationFor(item);
    if (destination != null && widget.onOpenSection != null) {
      Navigator.of(context).pop();
      widget.onOpenSection!(destination);
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _NotificationDetailPage(item: item),
    ));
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
                onTap: () => _openNotification(item),
              ),
            );
          },
        );
      },
    ),
  );
}


class _NotificationDetailPage extends StatelessWidget {
  const _NotificationDetailPage({required this.item});
  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Notification')),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      Icon(Icons.notifications_active_outlined, size: 42, color: Theme.of(context).colorScheme.primary),
      const SizedBox(height: 18),
      Text(item['title']?.toString() ?? 'Bakenye update', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
      const SizedBox(height: 12),
      Text(item['body']?.toString() ?? '', style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.6)),
      if (item['entity_id'] != null) ...[
        const SizedBox(height: 16),
        Text('Reference: ${item['entity_id']}', style: Theme.of(context).textTheme.bodySmall),
      ],
    ]),
  );
}

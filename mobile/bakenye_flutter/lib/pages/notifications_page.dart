import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/learning_repository.dart';
import '../widgets/published_admin_media_section.dart';
import 'news_page.dart';
import 'social_hub_page.dart';
import 'published_learning_page.dart';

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

  Future<void> _markRead(Map<String, dynamic> item) async {
    if (!widget.supabaseConfigured) return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null || item['is_read'] == true) return;
    await Supabase.instance.client
        .from('app_notifications')
        .update({'is_read': true})
        .eq('id', item['id'])
        .eq('user_id', user.id);
    if (mounted) setState(() => _items = _load());
  }

  Future<void> _openMediaFallback(String assetId) async {
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PublishedAdminMediaPage(assetId: assetId),
    ));
  }

  int? _destinationFor(Map<String, dynamic> item) {
    final type = (item['notification_type'] ?? '').toString().toLowerCase();
    if (type.contains('lesson') || type.contains('course') ||
        type.contains('exercise') || type.contains('learning') ||
        type.contains('pronunciation')) return 1;
    if (type.contains('news') || type.contains('announcement')) return 5;
    if (type.contains('community') || type.contains('post') ||
        type.contains('comment') || type.contains('message')) return 4;
    if (type.contains('video') || type.contains('clip')) return 3;
    if (type.contains('archive') || type.contains('document') ||
        type.contains('cultural')) return 7;
    if (type.contains('music') || type.contains('audio')) return 6;
    if (type.contains('explore') || type.contains('heritage')) return 2;
    return null;
  }

  Future<void> _open(Map<String, dynamic> item) async {
    final assetId = item['entity_id']?.toString();
    if (item['notification_type'] != 'admin_media_published' ||
        assetId == null ||
        assetId.isEmpty) {
      await _markRead(item);
      if (!mounted) return;
      final type = (item['notification_type'] ?? '').toString().toLowerCase();
      final socialTab = type.contains('message') || type.contains('direct_request')
          ? 1
          : type.contains('group') ? 2 : null;
      if (socialTab != null && widget.supabaseConfigured &&
          Supabase.instance.client.auth.currentUser != null) {
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => SocialHubPage(
            supabaseConfigured: true,
            onOpenSection: widget.onOpenSection,
            initialTab: socialTab,
          ),
        ));
        return;
      }
      final destination = _destinationFor(item);
      if (destination != null && widget.onOpenSection != null) {
        Navigator.of(context).pop();
        widget.onOpenSection!(destination);
      } else {
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => _NotificationDetailPage(item: item),
        ));
      }
      return;
    }

    try {
      await _markRead(item);
      final asset = await Supabase.instance.client
          .from('admin_media_assets')
          .select('target_record_type,target_record_id')
          .eq('id', assetId)
          .eq('review_status', 'approved')
          .eq('is_published', true)
          .maybeSingle();
      if (!mounted) return;

      final targetType = asset?['target_record_type']?.toString();
      final targetId = asset?['target_record_id']?.toString();
      if (targetId == null || targetId.isEmpty) {
        await _openMediaFallback(assetId);
        return;
      }

      if (targetType == 'learning_lesson') {
        final repository = LearningRepository(Supabase.instance.client);
        final lesson = await repository.getPublishedLessonById(targetId);
        if (!mounted) return;
        if (lesson != null) {
          await Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => PublishedLessonPage(
              lesson: lesson,
              repository: repository,
            ),
          ));
          return;
        }
      } else if (targetType == 'news_article') {
        final article = await Supabase.instance.client
            .from('app_news')
            .select('id,title,summary,body,category,published_at')
            .eq('id', targetId)
            .eq('is_published', true)
            .lte('published_at', DateTime.now().toUtc().toIso8601String())
            .maybeSingle();
        if (!mounted) return;
        if (article != null) {
          await Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => NewsArticlePage(
              article: Map<String, dynamic>.from(article),
            ),
          ));
          return;
        }
      }

      await _openMediaFallback(assetId);
    } catch (error, stackTrace) {
      debugPrint('Could not open notification destination: $error\\n$stackTrace');
      await _openMediaFallback(assetId);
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
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Notifications could not be loaded.'),
                    TextButton(
                      onPressed: () => setState(() => _items = _load()),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              );
            }
            final items = snapshot.data ?? [];
            if (items.isEmpty) {
              return Center(
                child: Text(
                  widget.supabaseConfigured
                      ? 'No notifications yet.'
                      : 'Notifications are unavailable until Supabase is configured.',
                ),
              );
            }
            return ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                return Card(
                  child: ListTile(
                    leading: Icon(
                      item['is_read'] == true
                          ? Icons.notifications_none
                          : Icons.notifications_active_outlined,
                    ),
                    title: Text(item['title']?.toString() ?? 'Bakenye update'),
                    subtitle: Text(item['body']?.toString() ?? ''),
                    trailing: item['is_read'] == true
                        ? null
                        : const Icon(
                            Icons.circle,
                            size: 9,
                            color: Colors.blue,
                          ),
                    onTap: () => _open(item),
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
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Icon(
              Icons.notifications_active_outlined,
              size: 42,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 18),
            Text(
              item['title']?.toString() ?? 'Bakenye update',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            Text(
              item['body']?.toString() ?? '',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            if (item['entity_id'] != null) ...[
              const SizedBox(height: 16),
              Text(
                'Reference: ${item['entity_id']}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      );
}

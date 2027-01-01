import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/content_category_style.dart';
import '../services/learning_repository.dart';
import '../widgets/published_admin_media_section.dart';
import 'admin_group_requests_page.dart';
import 'documents_page.dart';
import 'news_page.dart';
import 'published_learning_page.dart';
import 'social_hub_page.dart';
import 'videos_page.dart';
import 'vocabulary_page.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key, required this.supabaseConfigured, this.onOpenSection});
  final bool supabaseConfigured;
  final ValueChanged<int>? onOpenSection;
  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  late Future<List<Map<String, dynamic>>> _items;
  SupabaseClient get db => Supabase.instance.client;
  String? get userId => widget.supabaseConfigured ? db.auth.currentUser?.id : null;

  @override
  void initState() { super.initState(); _items = _load(); }

  Future<List<Map<String, dynamic>>> _load() async {
    final uid = userId;
    if (uid == null) return [];
    final rows = await db.from('app_notifications')
        .select('id,notification_type,title,body,entity_id,is_read,created_at')
        .eq('user_id', uid).order('created_at', ascending: false).limit(150);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _items = next);
    await next;
  }

  Future<void> _markRead(Map<String, dynamic> item) async {
    final uid = userId;
    if (uid == null || item['is_read'] == true) return;
    await db.from('app_notifications').update({'is_read': true})
        .eq('id', item['id']).eq('user_id', uid);
    if (mounted) await _refresh();
  }

  Future<void> _markAllRead() async {
    final uid = userId;
    if (uid == null) return;
    try {
      await db.from('app_notifications').update({'is_read': true})
          .eq('user_id', uid).eq('is_read', false);
      if (mounted) await _refresh();
    } catch (_) { _notice('Notifications could not be marked as read. Try again.'); }
  }

  void _notice(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openSocial({required int tab, String? chatId, bool isGroup = false, String? requestId, String? groupId}) async {
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SocialHubPage(
      supabaseConfigured: true,
      onOpenSection: widget.onOpenSection,
      initialTab: tab,
      initialChatId: chatId,
      initialChatIsGroup: isGroup,
      initialRequestId: requestId,
      initialGroupId: groupId,
    )));
  }

  Future<void> _openMediaFallback(String id) async {
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PublishedAdminMediaPage(assetId: id),
    ));
  }

  Future<void> _showContent(Map<String, dynamic> record, String type) async {
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) =>
      NotificationContentDetailPage(record: record, style: BakenyeCategoryStyle.forType(type))));
  }

  Future<void> _openArchive(String id) async {
    final document = await db.from('community_documents')
        .select('id,title,description,file_name,storage_path,mime_type,file_size')
        .eq('id', id).eq('review_status', 'approved').eq('is_published', true)
        .eq('is_demo', false).maybeSingle();
    if (!mounted) return;
    if (document != null) {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) =>
        CommunityDocumentReaderPage(document: Map<String, dynamic>.from(document))));
      return;
    }
    final record = await db.from('cultural_records')
        .select('id,record_type,title,summary,body,contributor_display_name,contributor_role,source_attribution,audio_url,media_url,media_path,media_paths,collection_key,language_code,source_reference')
        .eq('id', id).eq('is_published', true).eq('review_status', 'approved')
        .eq('permission_confirmed', true).maybeSingle();
    if (!mounted) return;
    if (record == null) { _notice('This archive item is no longer available.'); return; }
    await _showContent(Map<String, dynamic>.from(record), 'archive_published');
  }

  Future<void> _openPronunciation(String id) async {
    final row = await db.from('learning_pronunciation_entries')
        .select('id,lesson_id,lukenye_text,english_gloss,pronunciation_guide,audio_url,sample_sentence,speaker_name,dialect_note,storage_path')
        .eq('id', id).eq('review_status', 'approved').eq('is_demo', false).maybeSingle();
    if (!mounted) return;
    if (row == null) { _notice('This pronunciation entry is no longer available.'); return; }
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) =>
      VocabularyPage(supabaseConfigured: true, initialEntryId: id)));
  }

  Future<void> _openLearningMedia(String id) async {
    final row = await db.from('learning_media_assets')
        .select('id,lesson_id,title,description,media_type,media_url,thumbnail_url,duration_seconds,placeholder_label')
        .eq('id', id).eq('review_status', 'approved').eq('is_published', true).maybeSingle();
    if (!mounted) return;
    if (row == null) { _notice('This learning resource is no longer available.'); return; }
    final lessonId = row['lesson_id']?.toString();
    if (lessonId != null && lessonId.isNotEmpty) {
      final repository = LearningRepository(db);
      final lesson = await repository.getPublishedLessonById(lessonId);
      if (!mounted) return;
      if (lesson != null) {
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) =>
          PublishedLessonPage(lesson: lesson, repository: repository)));
        return;
      }
    }
    await _showContent(Map<String, dynamic>.from(row), 'learning_media_published');
  }

  Future<void> _open(Map<String, dynamic> item) async {
    final id = item['entity_id']?.toString();
    final type = (item['notification_type'] ?? '').toString().toLowerCase();
    try {
      await _markRead(item);
      if (!mounted) return;
      if (id != null && id.isNotEmpty) {
        if (type == 'admin_media_published') {
          final asset = await db.from('admin_media_assets')
              .select('target_record_type,target_record_id')
              .eq('id', id).eq('review_status', 'approved').eq('is_published', true).maybeSingle();
          if (!mounted) return;
          final targetType = asset?['target_record_type']?.toString();
          final targetId = asset?['target_record_id']?.toString();
          if (targetType == 'learning_lesson' && targetId != null && targetId.isNotEmpty) {
            final repository = LearningRepository(db);
            final lesson = await repository.getPublishedLessonById(targetId);
            if (!mounted) return;
            if (lesson != null) {
              await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) =>
                PublishedLessonPage(lesson: lesson, repository: repository)));
              return;
            }
          } else if (targetType == 'news_article' && targetId != null && targetId.isNotEmpty) {
            final article = await db.from('app_news')
                .select('id,title,summary,body,category,published_at')
                .eq('id', targetId).eq('is_published', true)
                .lte('published_at', DateTime.now().toUtc().toIso8601String()).maybeSingle();
            if (!mounted) return;
            if (article != null) {
              await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) =>
                NewsArticlePage(article: Map<String, dynamic>.from(article))));
              return;
            }
          }
          await _openMediaFallback(id);
          return;
        }
        if (type == 'video_published') {
          final clip = await db.from('video_clips').select('id').eq('id', id)
              .eq('review_status', 'approved').eq('is_published', true).maybeSingle();
          if (!mounted) return;
          if (clip != null) {
            await Navigator.of(context).push(MaterialPageRoute<void>(builder: (context) => Scaffold(
              appBar: AppBar(
                leading: BackButton(onPressed: () => Navigator.of(context).pop()),
                title: const Text('Videos'),
              ),
              body: VideosPage(supabaseConfigured: true, initialClipId: id),
            )));
          } else { _notice('This video is no longer available.'); }
          return;
        }
        if (type == 'archive_published') { await _openArchive(id); return; }
        if (type == 'pronunciation_published') { await _openPronunciation(id); return; }
        if (type == 'learning_media_published') { await _openLearningMedia(id); return; }
        if (type == 'message_request') { await _openSocial(tab: 1, requestId: id); return; }
        if (type == 'direct_message') { await _openSocial(tab: 1, chatId: id); return; }
        if (type == 'group_message') { await _openSocial(tab: 2, chatId: id, isGroup: true); return; }
        if (type == 'group_join_request') {
          await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) =>
            AdminGroupRequestsPage(initialRequestId: id)));
          return;
        }
      }

      final destination = _destinationFor(type);
      if (destination != null && widget.onOpenSection != null) {
        Navigator.of(context).pop();
        widget.onOpenSection!(destination);
      } else {
        await _showContent(item, type);
      }
    } catch (error, stackTrace) {
      debugPrint('Could not open notification destination: $error\\n$stackTrace');
      _notice('This notification could not be opened. Refresh and try again.');
    }
  }

  int? _destinationFor(String type) {
    if (type.contains('lesson') || type.contains('course') || type.contains('exercise') ||
        type.contains('learning') || type.contains('pronunciation')) return 1;
    if (type.contains('news') || type.contains('announcement')) return 5;
    if (type.contains('community') || type.contains('post') || type.contains('comment') || type.contains('message')) return 4;
    if (type.contains('video') || type.contains('clip')) return 3;
    if (type.contains('archive') || type.contains('document') || type.contains('cultural')) return 7;
    if (type.contains('music') || type.contains('audio')) return 6;
    if (type.contains('explore') || type.contains('heritage')) return 2;
    return null;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Notifications'),
      actions: [TextButton.icon(
        onPressed: userId == null ? null : _markAllRead,
        icon: const Icon(Icons.done_all_rounded),
        label: const Text('Mark all read'),
      )],
    ),
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: _items,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Notifications could not be loaded.'),
          TextButton(onPressed: () => setState(() => _items = _load()), child: const Text('Retry')),
        ]));
        final items = snapshot.data ?? [];
        if (items.isEmpty) return Center(child: Text(widget.supabaseConfigured
          ? 'No notifications yet.' : 'Notifications are unavailable until Supabase is configured.'));
        final groups = groupBakenyeNotifications(items);
        final unread = items.where((item) => item['is_read'] != true).length;
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 2, 6, 14),
                child: Row(children: [
                  Expanded(child: Text(unread == 0 ? 'You are all caught up.' :
                    '$unread unread ${unread == 1 ? 'notification' : 'notifications'}',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700))),
                  Text('${items.length} total', style: Theme.of(context).textTheme.labelMedium),
                ]),
              ),
              for (final group in groups)
                _NotificationCategorySection(group: group, onOpen: _open, onMarkRead: _markRead),
            ],
          ),
        );
      },
    ),
  );
}

class _NotificationCategorySection extends StatelessWidget {
  const _NotificationCategorySection({required this.group, required this.onOpen, required this.onMarkRead});
  final BakenyeNotificationGroup group;
  final ValueChanged<Map<String, dynamic>> onOpen;
  final ValueChanged<Map<String, dynamic>> onMarkRead;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final style = group.style;
    final foreground = style.foreground(brightness);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: true,
          leading: CircleAvatar(
            backgroundColor: style.surface(brightness),
            foregroundColor: foreground,
            child: Icon(style.icon),
          ),
          title: Text(style.label, style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text('${group.items.length} ${group.items.length == 1 ? 'update' : 'updates'}'),
          trailing: group.unreadCount == 0 ? const Icon(Icons.expand_more_rounded) :
            Badge(backgroundColor: foreground,
              label: Text(group.unreadCount > 99 ? '99+' : '${group.unreadCount}'),
              child: const Icon(Icons.expand_more_rounded)),
          children: [
            const Divider(height: 1),
            for (final item in group.items)
              _NotificationTile(
                item: item,
                style: style,
                onOpen: () => onOpen(item),
                onMarkRead: item['is_read'] == true ? null : () => onMarkRead(item),
              ),
          ],
        ),
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.item, required this.style, required this.onOpen, required this.onMarkRead});
  final Map<String, dynamic> item;
  final BakenyeCategoryStyle style;
  final VoidCallback onOpen;
  final VoidCallback? onMarkRead;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isRead = item['is_read'] == true;
    final date = DateTime.tryParse(item['created_at']?.toString() ?? '');
    final timestamp = date == null ? '' :
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')} · ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 38, height: 38,
            decoration: BoxDecoration(color: style.surface(brightness), borderRadius: BorderRadius.circular(12)),
            child: Icon(style.icon, color: style.foreground(brightness), size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item['title']?.toString() ?? 'Bakenye update',
              style: TextStyle(fontWeight: isRead ? FontWeight.w500 : FontWeight.w800,
                color: Theme.of(context).colorScheme.onSurface)),
            if ((item['body']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(item['body'].toString(), style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.35)),
            ],
            if (timestamp.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(timestamp, style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ],
          ])),
          if (!isRead)
            IconButton(tooltip: 'Mark as read', onPressed: onMarkRead,
              icon: Icon(Icons.mark_email_read_outlined, color: style.foreground(brightness)))
          else
            const Padding(padding: EdgeInsets.only(top: 10, right: 10),
              child: Icon(Icons.check_circle_outline_rounded, size: 18)),
        ]),
      ),
    );
  }
}

class NotificationContentDetailPage extends StatelessWidget {
  const NotificationContentDetailPage({super.key, required this.record, required this.style});
  final Map<String, dynamic> record;
  final BakenyeCategoryStyle style;

  @override
  Widget build(BuildContext context) {
    final title = record['title']?.toString().trim().isNotEmpty == true
      ? record['title'].toString() : record['lukenye_text']?.toString() ?? 'Bakenye update';
    final body = record['body']?.toString() ?? record['summary']?.toString() ??
      record['description']?.toString() ?? record['english_gloss']?.toString() ?? '';
    final fields = <(String, String)>[
      ('Lukenye', record['lukenye_text']?.toString() ?? ''),
      ('English meaning', record['english_gloss']?.toString() ?? ''),
      ('Pronunciation', record['pronunciation_guide']?.toString() ?? ''),
      ('Sample sentence', record['sample_sentence']?.toString() ?? ''),
      ('Speaker', record['speaker_name']?.toString() ?? ''),
      ('Dialect note', record['dialect_note']?.toString() ?? ''),
      ('Contributor', record['contributor_display_name']?.toString() ?? ''),
      ('Source', record['source_attribution']?.toString() ?? ''),
      ('Media type', record['media_type']?.toString() ?? ''),
    ].where((field) => field.$2.trim().isNotEmpty).toList();
    return Scaffold(
      appBar: AppBar(title: Text(style.label)),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        CircleAvatar(
          radius: 26,
          backgroundColor: style.surface(Theme.of(context).brightness),
          foregroundColor: style.foreground(Theme.of(context).brightness),
          child: Icon(style.icon, size: 27)),
        const SizedBox(height: 18),
        Text(title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        if (body.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(body, style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.55)),
        ],
        for (final field in fields) ...[
          const Divider(height: 24),
          Text(field.$1, style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 4),
          SelectableText(field.$2, style: Theme.of(context).textTheme.bodyLarge),
        ],
      ]),
    );
  }
}

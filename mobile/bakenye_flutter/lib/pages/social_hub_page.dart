import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'members_page.dart';

class SocialHubPage extends StatefulWidget {
  const SocialHubPage({super.key, required this.supabaseConfigured, this.onOpenSection, this.initialTab = 0});
  final bool supabaseConfigured;
  final ValueChanged<int>? onOpenSection;
  final int initialTab;
  @override
  State<SocialHubPage> createState() => _SocialHubPageState();
}

class _SocialHubPageState extends State<SocialHubPage> with WidgetsBindingObserver {
  Timer? _presenceTimer;
  SupabaseClient get db => Supabase.instance.client;
  String get uid => db.auth.currentUser!.id;
  Map<String, dynamic>? profile;
  String? error;
  bool get signedIn => widget.supabaseConfigured && db.auth.currentUser != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (signedIn) {
      loadProfile();
      _markOnline();
      _presenceTimer = Timer.periodic(const Duration(minutes: 1), (_) => _markOnline());
    }
  }

  @override
  void dispose() {
    _presenceTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && signedIn) {
      _markOnline();
      _presenceTimer ??= Timer.periodic(const Duration(minutes: 1), (_) => _markOnline());
    } else {
      _presenceTimer?.cancel();
      _presenceTimer = null;
    }
  }

  Future<void> _markOnline() async {
    try {
      await db.from('member_profiles').update({
        'last_seen_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('user_id', uid);
    } catch (_) {
      // Presence is optional; privacy and messaging must keep working if it fails.
    }
  }

  Future<void> loadProfile() async {
    try {
      final row = await db.from('member_profiles').select('user_id,username,display_name,bio,is_discoverable,show_online_status,avatar_path,last_seen_at').eq('user_id', uid).maybeSingle();
      if (mounted) setState(() { profile = row; error = row == null ? 'Member profile is not ready.' : null; });
    } catch (_) {
      if (mounted) setState(() => error = 'Could not load your profile. Check your connection.');
    }
  }

  void notice(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> editProfile() async {
    if (profile == null) { await loadProfile(); return; }
    final name = TextEditingController(text: profile!['display_name']?.toString() ?? '');
    final username = TextEditingController(text: profile!['username']?.toString() ?? '');
    final bio = TextEditingController(text: profile!['bio']?.toString() ?? '');
    bool discoverable = profile!['is_discoverable'] == true;
    bool showOnlineStatus = profile!['show_online_status'] == true;
    Uint8List? avatarBytes;
    String? avatarFileName;
    String? validation;
    final saved = await showDialog<bool>(context: context, builder: (dialog) =>
      StatefulBuilder(builder: (context, update) => AlertDialog(
        title: const Text('Edit member profile'),
        content: SizedBox(width: 460, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            CircleAvatar(
              radius: 28,
              backgroundImage: avatarBytes == null ? null : MemoryImage(avatarBytes!),
              child: avatarBytes == null ? const Icon(Icons.person_outline) : null,
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(avatarFileName ?? (profile!['avatar_path'] == null ? 'No profile picture' : 'Profile picture saved'))),
            TextButton.icon(
              onPressed: () async {
                final picked = await FilePicker.platform.pickFiles(
                  type: FileType.custom,
                  allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
                  withData: true,
                );
                if (picked != null && picked.files.single.bytes != null) {
                  update(() {
                    avatarBytes = picked.files.single.bytes;
                    avatarFileName = picked.files.single.name;
                  });
                }
              },
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Choose'),
            ),
          ]),
          const SizedBox(height: 12),
          TextField(controller: name, maxLength: 40, decoration: const InputDecoration(labelText: 'Display name')),
          TextField(controller: username, maxLength: 24, decoration: const InputDecoration(labelText: 'Username', prefixText: '@')),
          TextField(controller: bio, maxLength: 240, maxLines: 3, decoration: const InputDecoration(labelText: 'Bio')),
          SwitchListTile(value: discoverable, onChanged: (v) => update(() => discoverable = v),
            title: const Text('Allow discovery'), subtitle: const Text('Show your profile to eligible adult members.')),
          SwitchListTile(value: showOnlineStatus, onChanged: (v) => update(() => showOnlineStatus = v),
            title: const Text('Show online status'), subtitle: const Text('Let discoverable members see when you are active.')),
          const Text('Avoid sharing private contact details or your home address. Profile pictures are stored privately.'),
          if (validation != null) Text(validation!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            if (name.text.trim().isEmpty || !RegExp(r'^[a-z0-9_]{3,24}
  }

  @override
  Widget build(BuildContext context) {
    if (!signedIn) return Scaffold(appBar: AppBar(title: const Text('Social Hub')), body: const Center(child: Text('Sign in to access the adult community.')));
    return Scaffold(appBar: AppBar(title: const Text('Social Hub')), body: DefaultTabController(length: 5, initialIndex: widget.initialTab.clamp(0, 4), child: Column(children: [
      ListTile(
        leading: MemberAvatar(path: profile?['avatar_path']?.toString(), radius: 24),
        title: Text(profile?['display_name']?.toString() ?? 'Member profile'),
        subtitle: Text(error ?? (profile?['is_discoverable'] == true ? 'Discoverable' : 'Private profile')),
        trailing: IconButton(onPressed: editProfile, icon: const Icon(Icons.edit_outlined)),
      ),
      const TabBar(isScrollable: true, tabs: [
        Tab(text: 'Members'), Tab(text: 'Messages'), Tab(text: 'Groups'), Tab(text: 'Alerts'), Tab(text: 'Blocked'),
      ]),
      Expanded(child: TabBarView(children: [
        const MembersPage(), _SocialList(kind: 'messages'),
        _SocialList(kind: 'groups'), _SocialList(kind: 'notifications', onOpenSection: widget.onOpenSection), _SocialList(kind: 'blocked'),
      ])),
    ])));
  }
}

class _SocialList extends StatefulWidget {
  const _SocialList({required this.kind, this.onOpenSection});
  final String kind;
  final ValueChanged<int>? onOpenSection;
  @override
  State<_SocialList> createState() => _SocialListState();
}

class _SocialListState extends State<_SocialList> {
  SupabaseClient get db => Supabase.instance.client;
  String get uid => db.auth.currentUser!.id;
  List<Map<String, dynamic>> rows = [];
  List<Map<String, dynamic>> joinRequests = [];
  Map<String, String> blockedNames = {};
  bool loading = true;
  String? error;

  @override
  void initState() { super.initState(); refresh(); }

  Future<void> refresh() async {
    if (mounted) setState(() { loading = true; error = null; });
    try {
      List<dynamic> data;
      List<Map<String, dynamic>> loadedJoinRequests = [];
      Map<String, String> loadedBlockedNames = {};
      switch (widget.kind) {
        case 'discover':
          data = await db.from('member_profiles').select('user_id,username,display_name,bio')
            .eq('is_discoverable', true).neq('user_id', uid).order('display_name').limit(100);
          break;
        case 'messages':
          data = await db.from('direct_message_requests').select('id,sender_id,recipient_id,intro_message,status,created_at').order('created_at', ascending: false).limit(100);
          break;
        case 'groups':
          data = await db.from('community_groups').select('id,name,description,visibility,created_at').eq('is_active', true).eq('visibility', 'listed').order('name').limit(100);
          final requests = await db.from('community_group_join_requests')
              .select('id,group_id,status,created_at,community_groups(name)')
              .eq('user_id', uid).order('created_at', ascending: false).limit(100);
          loadedJoinRequests = requests.map((row) => Map<String, dynamic>.from(row)).toList();
          break;
        case 'notifications':
          data = await db.from('app_notifications').select('id,notification_type,title,body,entity_id,is_read,created_at').eq('user_id', uid).order('created_at', ascending: false).limit(100);
          break;
        default:
          data = await db.from('user_blocks').select('blocked_id,created_at').eq('blocker_id', uid).order('created_at', ascending: false).limit(100);
          final blockedIds = data.map((row) => (row as Map)['blocked_id'].toString()).toList();
          if (blockedIds.isNotEmpty) {
            try {
              final profiles = await db.from('member_profiles').select('user_id,display_name,username').inFilter('user_id', blockedIds);
              for (final profile in profiles) {
                final map = Map<String, dynamic>.from(profile);
                final label = (map['display_name'] ?? '').toString().trim();
                final username = (map['username'] ?? '').toString().trim();
                loadedBlockedNames[map['user_id'].toString()] = label.isNotEmpty ? label : (username.isNotEmpty ? '@$username' : 'Blocked member');
              }
            } catch (_) {
              // Profile visibility is intentionally limited by RLS; use a neutral label below.
            }
          }
      }
      if (mounted) setState(() {
        rows = data.cast<Map<String, dynamic>>();
        joinRequests = loadedJoinRequests;
        blockedNames = loadedBlockedNames;
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() { loading = false; error = 'Could not load community data. Check the backend and retry.'; });
    }
  }

  Future<bool> action(Future<void> Function() work) async {
    try { await work(); await refresh(); return true; }
    catch (_) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Action failed. Check permissions or try again.'))); return false; }
  }

  Future<String?> prompt(String title, {int max = 500}) async {
    final c = TextEditingController();
    final result = await showDialog<String>(context: context, builder: (d) => AlertDialog(
      title: Text(title), content: TextField(controller: c, maxLength: max, maxLines: 3),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Submit')),
      ],
    ));
    c.dispose();
    return result == null || result.isEmpty ? null : result;
  }


  Future<void> request(Map<String, dynamic> row) async {
    final message = await prompt('Message request');
    if (message == null || !mounted) return;
    await action(() async {
      await db.from('direct_message_requests').insert({'sender_id': uid, 'recipient_id': row['user_id'], 'intro_message': message});
    });
  }

  Future<void> respond(Map<String, dynamic> row, String status) async {
    final isRecipient = row['recipient_id'] == uid;
    final isSender = row['sender_id'] == uid;
    final recipientAction = isRecipient && (status == 'accepted' || status == 'declined');
    final senderAction = isSender && status == 'cancelled';
    if (!recipientAction && !senderAction) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Only the recipient can accept or decline. The sender can cancel a pending request.'),
      ));
      return;
    }
    await action(() async {
      await db.from('direct_message_requests')
          .update({'status': status})
          .eq('id', row['id'])
          .eq('status', 'pending');
    });
  }


  Future<void> requestGroupJoin(Map<String, dynamic> row) async {
    final message = await prompt('Request to join ${row['name']}', max: 500);
    if (message == null || !mounted) return;
    final submitted = await action(() async {
      final existing = await db.from('community_group_join_requests')
          .select('id').eq('group_id', row['id']).eq('user_id', uid)
          .eq('status', 'pending').maybeSingle();
      if (existing != null) throw StateError('A request is already pending.');
      await db.from('community_group_join_requests').insert({
        'group_id': row['id'], 'user_id': uid, 'message': message,
      });
    });
    if (submitted && mounted) ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Join request submitted for administrator review.')),
    );
  }

  Future<void> blockMember(Map<String, dynamic> row) async {
    final confirmed = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Block this member?'),
      content: const Text('They will no longer be able to contact you through supported community messaging.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Block')),
      ],
    ));
    if (confirmed != true || !mounted) return;
    final blocked = await action(() async {
      await db.from('user_blocks').insert({'blocker_id': uid, 'blocked_id': row['user_id']});
    });
    if (blocked && mounted) ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Member blocked.')),
    );
  }

  Future<void> reportMember(Map<String, dynamic> row) async {
    const reasons = ['harassment', 'bullying', 'hate', 'sexual_content', 'spam', 'scam', 'self_harm', 'privacy', 'underage_safety', 'other'];
    String reason = 'harassment';
    final details = TextEditingController();
    final submit = await showDialog<bool>(context: context, builder: (d) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: const Text('Report member'),
        content: SizedBox(width: 420, child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(
            value: reason,
            items: reasons.map((v) => DropdownMenuItem(value: v, child: Text(v.replaceAll('_', ' ')))).toList(),
            onChanged: (v) { if (v != null) update(() => reason = v); },
            decoration: const InputDecoration(labelText: 'Reason'),
          ),
          TextField(controller: details, maxLength: 2000, maxLines: 3,
            decoration: const InputDecoration(labelText: 'Details (optional)')),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Submit report')),
        ],
      ),
    ));
    if (submit == true && mounted) {
      final reported = await action(() async {
        await db.from('user_safety_reports').insert({
          'reporter_id': uid, 'reported_user_id': row['user_id'],
          'reason': reason, 'details': details.text.trim(),
        });
      });
      if (reported && mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Report submitted to the moderation team.')),
      );
    }
    details.dispose();
  }


  Future<void> unblockMember(Map<String, dynamic> row) async {
    final confirmed = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Unblock this member?'),
      content: const Text('They may be able to contact you again if other community rules allow it.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Unblock')),
      ],
    ));
    if (confirmed != true) return;
    await action(() async {
      await db.from('user_blocks').delete().eq('blocker_id', uid).eq('blocked_id', row['blocked_id']);
    });
  }

  Future<void> openNotification(Map<String, dynamic> row) async {
    try {
      if (row['is_read'] != true) {
        await db.from('app_notifications').update({'is_read': true})
            .eq('id', row['id']).eq('user_id', uid);
      }
      if (!mounted) return;
      final type = (row['notification_type'] ?? '').toString().toLowerCase();
      if (type.contains('message') || type.contains('direct_request')) {
        DefaultTabController.of(context).animateTo(1);
        await refresh();
        return;
      }
      if (type.contains('group')) {
        DefaultTabController.of(context).animateTo(2);
        await refresh();
        return;
      }
      int? destination;
      if (type.contains('lesson') || type.contains('course') || type.contains('exercise') || type.contains('learning') || type.contains('pronunciation')) destination = 1;
      else if (type.contains('news') || type.contains('announcement')) destination = 5;
      else if (type.contains('community') || type.contains('post') || type.contains('comment') || type.contains('message') || type.contains('group')) destination = 4;
      else if (type.contains('video') || type.contains('clip')) destination = 3;
      else if (type.contains('archive') || type.contains('document') || type.contains('cultural')) destination = 7;
      else if (type.contains('music') || type.contains('audio')) destination = 6;
      else if (type.contains('explore') || type.contains('heritage')) destination = 2;
      if (destination != null && widget.onOpenSection != null) {
        Navigator.of(context).pop();
        widget.onOpenSection!(destination);
        return;
      }

      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => _SocialNotificationDetail(item: row),
      ));
      if (mounted) await refresh();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open this notification.')));
    }
  }

  Future<void> openChat(Map<String, dynamic> row) async {
    final other = row['sender_id'] == uid ? row['recipient_id'] : row['sender_id'];
    try {
      final conversation = await db.from('direct_conversations').select('id')
        .or('and(user_one.eq.$uid,user_two.eq.$other),and(user_one.eq.$other,user_two.eq.$uid)').maybeSingle();
      if (conversation == null) throw StateError('Conversation not ready');
      final id = conversation['id'];
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _ChatPage(
        conversationId: id.toString(), isGroup: false,
      )));
      await refresh();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Conversation unavailable.')));
    }
  }

  Future<void> openGroup(Map<String, dynamic> row) async {
    final id = row['id'].toString();
    try {
      final member = await db.from('community_group_members').select('member_role').eq('group_id', id).eq('user_id', uid).maybeSingle();
      if (member == null) {
        await requestGroupJoin(row);
        return;
      }
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _ChatPage(conversationId: id, isGroup: true)));
      await refresh();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open group.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (error != null) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(error!), TextButton(onPressed: refresh, child: const Text('Retry')),
    ]));
    return RefreshIndicator(onRefresh: refresh, child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
      if (rows.isEmpty && (widget.kind != 'groups' || joinRequests.isEmpty)) const Padding(padding: EdgeInsets.all(20), child: Text('Nothing here yet.')),
      if (widget.kind == 'groups' && joinRequests.isNotEmpty) ...[
        const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Your group requests', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
        for (final request in joinRequests)
          Card(child: ListTile(
            leading: const Icon(Icons.hourglass_top_outlined),
            title: Text((request['community_groups'] is Map ? (request['community_groups'] as Map)['name'] : null)?.toString() ?? 'Community group'),
            subtitle: Text('Request status: ${request['status']}'),
            trailing: Text((request['status'] ?? '').toString().toUpperCase()),
          )),
        const Divider(height: 24),
        const Text('Discover groups', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      ],
      for (final row in rows)
        Card(child: ListTile(
          title: Text((widget.kind == 'blocked' ? (blockedNames[row['blocked_id'].toString()] ?? 'Blocked member') : (row['display_name'] ?? row['name'] ?? row['title'] ?? row['intro_message'] ?? 'Message request')).toString()),
          subtitle: Text((row['bio'] ?? row['description'] ?? row['body'] ?? row['username'] ?? row['status'] ?? '').toString()),
          onTap: widget.kind == 'groups' ? () => openGroup(row) : widget.kind == 'messages' && row['status'] == 'accepted' ? () => openChat(row) : widget.kind == 'notifications' ? () => openNotification(row) : null,
          trailing: widget.kind == 'discover'
            ? Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(tooltip: 'Request message', icon: const Icon(Icons.mail_outline), onPressed: () => request(row)),
                PopupMenuButton<String>(onSelected: (v) { if (v == 'report') reportMember(row); if (v == 'block') blockMember(row); }, itemBuilder: (_) => const [
                  PopupMenuItem(value: 'report', child: Text('Report member')),
                  PopupMenuItem(value: 'block', child: Text('Block member')),
                ]),
              ])
            : widget.kind == 'messages' && row['recipient_id'] == uid && row['status'] == 'pending'
              ? PopupMenuButton<String>(onSelected: (v) => respond(row, v), itemBuilder: (_) => const [
                  PopupMenuItem(value: 'accepted', child: Text('Accept')),
                  PopupMenuItem(value: 'declined', child: Text('Decline')),
                ])
              : widget.kind == 'messages' && row['sender_id'] == uid && row['status'] == 'pending'
              ? IconButton(tooltip: 'Cancel request', icon: const Icon(Icons.cancel_outlined), onPressed: () => respond(row, 'cancelled'))
              : widget.kind == 'notifications' && row['is_read'] != true ? const Icon(Icons.mark_email_unread_outlined) : widget.kind == 'notifications' ? const Icon(Icons.mark_email_read_outlined) : widget.kind == 'blocked' ? TextButton(onPressed: () => unblockMember(row), child: const Text('Unblock')) : null,
        )),
    ]));
  }
}

class _ChatPage extends StatefulWidget {
  const _ChatPage({required this.conversationId, required this.isGroup});
  final String conversationId;
  final bool isGroup;
  @override
  State<_ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<_ChatPage> {
  final input = TextEditingController();
  List<Map<String, dynamic>> messages = [];
  bool loading = true;
  bool sending = false;
  String? error;
  SupabaseClient get db => Supabase.instance.client;
  String get table => widget.isGroup ? 'community_group_messages' : 'direct_messages';
  String get column => widget.isGroup ? 'group_id' : 'conversation_id';
  @override
  void initState() { super.initState(); load(); }
  @override
  void dispose() { input.dispose(); super.dispose(); }

  Future<void> load() async {
    try {
      final rows = await db.from(table).select('id,sender_id,body,created_at')
        .eq(column, widget.conversationId).order('created_at', ascending: false).limit(100);
      if (mounted) setState(() { messages = List<Map<String, dynamic>>.from(rows); loading = false; error = null; });
    } catch (_) {
      if (mounted) setState(() { loading = false; error = 'Could not load messages.'; });
    }
  }

  Future<void> send() async {
    final body = input.text.trim();
    if (body.isEmpty || sending) return;
    setState(() => sending = true);
    try {
      await db.from(table).insert({column: widget.conversationId, 'sender_id': db.auth.currentUser!.id, 'body': body});
      input.clear();
      await load();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Message could not be sent.')));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.isGroup ? 'Group chat' : 'Direct messages'),
      actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh))]),
    body: Column(children: [
      Expanded(child: loading ? const Center(child: CircularProgressIndicator())
        : error != null ? Center(child: Text(error!))
        : ListView.builder(reverse: true, itemCount: messages.length, itemBuilder: (context, i) {
          final row = messages[i];
          final mine = row['sender_id'] == db.auth.currentUser?.id;
          return Align(alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
            child: Card(child: Padding(padding: const EdgeInsets.all(12), child: Text(row['body'].toString()))));
        })),
      SafeArea(top: false, child: Padding(padding: const EdgeInsets.all(8), child: Row(children: [
        Expanded(child: TextField(controller: input, maxLength: 4000, decoration: const InputDecoration(hintText: 'Write a message', counterText: ''))),
        IconButton(onPressed: sending ? null : send, icon: const Icon(Icons.send)),
      ]))),
    ]),
  );
}


class _SocialNotificationDetail extends StatelessWidget {
  const _SocialNotificationDetail({required this.item});
  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Notification')),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      Text(item['title']?.toString() ?? 'Bakenye update',
        style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 12),
      Text(item['body']?.toString() ?? ''),
    ]),
  );
}
).hasMatch(username.text.trim().toLowerCase())) {
              update(() => validation = 'Enter a name and a valid username (3–24 letters, digits or underscores).');
              return;
            }
            Navigator.pop(dialog, true);
          }, child: const Text('Save')),
        ],
      )));
    if (saved == true && mounted) {
      try {
        final oldAvatarPath = profile!['avatar_path']?.toString();
        String? avatarPath = oldAvatarPath;
        if (avatarBytes != null && avatarFileName != null) {
          final extension = avatarFileName!.split('.').last.toLowerCase();
          final contentType = switch (extension) {
            'jpg' || 'jpeg' => 'image/jpeg',
            'png' => 'image/png',
            'webp' => 'image/webp',
            _ => throw StateError('Unsupported image format'),
          };
          avatarPath = '$uid/${DateTime.now().microsecondsSinceEpoch}.$extension';
          await db.storage.from('member-avatars').uploadBinary(
            avatarPath,
            avatarBytes!,
            fileOptions: FileOptions(contentType: contentType),
          );
        }
        await db.from('member_profiles').update({
          'display_name': name.text.trim(), 'username': username.text.trim().toLowerCase(),
          'bio': bio.text.trim(), 'is_discoverable': discoverable,
          'show_online_status': showOnlineStatus,
          'avatar_path': avatarPath,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('user_id', uid);
        if (oldAvatarPath != null && oldAvatarPath != avatarPath) {
          try { await db.storage.from('member-avatars').remove([oldAvatarPath]); } catch (_) {}
        }
        await loadProfile();
        notice('Profile updated.');
      } on PostgrestException catch (e) {
        notice(e.code == '23505' ? 'Username already taken.' : 'Could not save profile.');
      } catch (_) { notice('Could not save profile. Check the image format and connection.'); }
    }
    name.dispose(); username.dispose(); bio.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!signedIn) return Scaffold(appBar: AppBar(title: const Text('Social Hub')), body: const Center(child: Text('Sign in to access the adult community.')));
    return Scaffold(appBar: AppBar(title: const Text('Social Hub')), body: DefaultTabController(length: 5, initialIndex: widget.initialTab.clamp(0, 4), child: Column(children: [
      ListTile(
        leading: const CircleAvatar(child: Icon(Icons.person_outline)),
        title: Text(profile?['display_name']?.toString() ?? 'Member profile'),
        subtitle: Text(error ?? (profile?['is_discoverable'] == true ? 'Discoverable' : 'Private profile')),
        trailing: IconButton(onPressed: editProfile, icon: const Icon(Icons.edit_outlined)),
      ),
      const TabBar(isScrollable: true, tabs: [
        Tab(text: 'Discover'), Tab(text: 'Messages'), Tab(text: 'Groups'), Tab(text: 'Alerts'), Tab(text: 'Blocked'),
      ]),
      Expanded(child: TabBarView(children: [
        _SocialList(kind: 'discover'), _SocialList(kind: 'messages'),
        _SocialList(kind: 'groups'), _SocialList(kind: 'notifications', onOpenSection: widget.onOpenSection), _SocialList(kind: 'blocked'),
      ])),
    ])));
  }
}

class _SocialList extends StatefulWidget {
  const _SocialList({required this.kind, this.onOpenSection});
  final String kind;
  final ValueChanged<int>? onOpenSection;
  @override
  State<_SocialList> createState() => _SocialListState();
}

class _SocialListState extends State<_SocialList> {
  SupabaseClient get db => Supabase.instance.client;
  String get uid => db.auth.currentUser!.id;
  List<Map<String, dynamic>> rows = [];
  List<Map<String, dynamic>> joinRequests = [];
  Map<String, String> blockedNames = {};
  bool loading = true;
  String? error;

  @override
  void initState() { super.initState(); refresh(); }

  Future<void> refresh() async {
    if (mounted) setState(() { loading = true; error = null; });
    try {
      List<dynamic> data;
      List<Map<String, dynamic>> loadedJoinRequests = [];
      Map<String, String> loadedBlockedNames = {};
      switch (widget.kind) {
        case 'discover':
          data = await db.from('member_profiles').select('user_id,username,display_name,bio')
            .eq('is_discoverable', true).neq('user_id', uid).order('display_name').limit(100);
          break;
        case 'messages':
          data = await db.from('direct_message_requests').select('id,sender_id,recipient_id,intro_message,status,created_at').order('created_at', ascending: false).limit(100);
          break;
        case 'groups':
          data = await db.from('community_groups').select('id,name,description,visibility,created_at').eq('is_active', true).eq('visibility', 'listed').order('name').limit(100);
          final requests = await db.from('community_group_join_requests')
              .select('id,group_id,status,created_at,community_groups(name)')
              .eq('user_id', uid).order('created_at', ascending: false).limit(100);
          loadedJoinRequests = requests.map((row) => Map<String, dynamic>.from(row)).toList();
          break;
        case 'notifications':
          data = await db.from('app_notifications').select('id,notification_type,title,body,entity_id,is_read,created_at').eq('user_id', uid).order('created_at', ascending: false).limit(100);
          break;
        default:
          data = await db.from('user_blocks').select('blocked_id,created_at').eq('blocker_id', uid).order('created_at', ascending: false).limit(100);
          final blockedIds = data.map((row) => (row as Map)['blocked_id'].toString()).toList();
          if (blockedIds.isNotEmpty) {
            try {
              final profiles = await db.from('member_profiles').select('user_id,display_name,username').inFilter('user_id', blockedIds);
              for (final profile in profiles) {
                final map = Map<String, dynamic>.from(profile);
                final label = (map['display_name'] ?? '').toString().trim();
                final username = (map['username'] ?? '').toString().trim();
                loadedBlockedNames[map['user_id'].toString()] = label.isNotEmpty ? label : (username.isNotEmpty ? '@$username' : 'Blocked member');
              }
            } catch (_) {
              // Profile visibility is intentionally limited by RLS; use a neutral label below.
            }
          }
      }
      if (mounted) setState(() {
        rows = data.cast<Map<String, dynamic>>();
        joinRequests = loadedJoinRequests;
        blockedNames = loadedBlockedNames;
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() { loading = false; error = 'Could not load community data. Check the backend and retry.'; });
    }
  }

  Future<bool> action(Future<void> Function() work) async {
    try { await work(); await refresh(); return true; }
    catch (_) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Action failed. Check permissions or try again.'))); return false; }
  }

  Future<String?> prompt(String title, {int max = 500}) async {
    final c = TextEditingController();
    final result = await showDialog<String>(context: context, builder: (d) => AlertDialog(
      title: Text(title), content: TextField(controller: c, maxLength: max, maxLines: 3),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Submit')),
      ],
    ));
    c.dispose();
    return result == null || result.isEmpty ? null : result;
  }


  Future<void> request(Map<String, dynamic> row) async {
    final message = await prompt('Message request');
    if (message == null || !mounted) return;
    await action(() async {
      await db.from('direct_message_requests').insert({'sender_id': uid, 'recipient_id': row['user_id'], 'intro_message': message});
    });
  }

  Future<void> respond(Map<String, dynamic> row, String status) async {
    final isRecipient = row['recipient_id'] == uid;
    final isSender = row['sender_id'] == uid;
    final recipientAction = isRecipient && (status == 'accepted' || status == 'declined');
    final senderAction = isSender && status == 'cancelled';
    if (!recipientAction && !senderAction) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Only the recipient can accept or decline. The sender can cancel a pending request.'),
      ));
      return;
    }
    await action(() async {
      await db.from('direct_message_requests')
          .update({'status': status})
          .eq('id', row['id'])
          .eq('status', 'pending');
    });
  }


  Future<void> requestGroupJoin(Map<String, dynamic> row) async {
    final message = await prompt('Request to join ${row['name']}', max: 500);
    if (message == null || !mounted) return;
    final submitted = await action(() async {
      final existing = await db.from('community_group_join_requests')
          .select('id').eq('group_id', row['id']).eq('user_id', uid)
          .eq('status', 'pending').maybeSingle();
      if (existing != null) throw StateError('A request is already pending.');
      await db.from('community_group_join_requests').insert({
        'group_id': row['id'], 'user_id': uid, 'message': message,
      });
    });
    if (submitted && mounted) ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Join request submitted for administrator review.')),
    );
  }

  Future<void> blockMember(Map<String, dynamic> row) async {
    final confirmed = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Block this member?'),
      content: const Text('They will no longer be able to contact you through supported community messaging.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Block')),
      ],
    ));
    if (confirmed != true || !mounted) return;
    final blocked = await action(() async {
      await db.from('user_blocks').insert({'blocker_id': uid, 'blocked_id': row['user_id']});
    });
    if (blocked && mounted) ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Member blocked.')),
    );
  }

  Future<void> reportMember(Map<String, dynamic> row) async {
    const reasons = ['harassment', 'bullying', 'hate', 'sexual_content', 'spam', 'scam', 'self_harm', 'privacy', 'underage_safety', 'other'];
    String reason = 'harassment';
    final details = TextEditingController();
    final submit = await showDialog<bool>(context: context, builder: (d) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: const Text('Report member'),
        content: SizedBox(width: 420, child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(
            value: reason,
            items: reasons.map((v) => DropdownMenuItem(value: v, child: Text(v.replaceAll('_', ' ')))).toList(),
            onChanged: (v) { if (v != null) update(() => reason = v); },
            decoration: const InputDecoration(labelText: 'Reason'),
          ),
          TextField(controller: details, maxLength: 2000, maxLines: 3,
            decoration: const InputDecoration(labelText: 'Details (optional)')),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Submit report')),
        ],
      ),
    ));
    if (submit == true && mounted) {
      final reported = await action(() async {
        await db.from('user_safety_reports').insert({
          'reporter_id': uid, 'reported_user_id': row['user_id'],
          'reason': reason, 'details': details.text.trim(),
        });
      });
      if (reported && mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Report submitted to the moderation team.')),
      );
    }
    details.dispose();
  }


  Future<void> unblockMember(Map<String, dynamic> row) async {
    final confirmed = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Unblock this member?'),
      content: const Text('They may be able to contact you again if other community rules allow it.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Unblock')),
      ],
    ));
    if (confirmed != true) return;
    await action(() async {
      await db.from('user_blocks').delete().eq('blocker_id', uid).eq('blocked_id', row['blocked_id']);
    });
  }

  Future<void> openNotification(Map<String, dynamic> row) async {
    try {
      if (row['is_read'] != true) {
        await db.from('app_notifications').update({'is_read': true})
            .eq('id', row['id']).eq('user_id', uid);
      }
      if (!mounted) return;
      final type = (row['notification_type'] ?? '').toString().toLowerCase();
      if (type.contains('message') || type.contains('direct_request')) {
        DefaultTabController.of(context).animateTo(1);
        await refresh();
        return;
      }
      if (type.contains('group')) {
        DefaultTabController.of(context).animateTo(2);
        await refresh();
        return;
      }
      int? destination;
      if (type.contains('lesson') || type.contains('course') || type.contains('exercise') || type.contains('learning') || type.contains('pronunciation')) destination = 1;
      else if (type.contains('news') || type.contains('announcement')) destination = 5;
      else if (type.contains('community') || type.contains('post') || type.contains('comment') || type.contains('message') || type.contains('group')) destination = 4;
      else if (type.contains('video') || type.contains('clip')) destination = 3;
      else if (type.contains('archive') || type.contains('document') || type.contains('cultural')) destination = 7;
      else if (type.contains('music') || type.contains('audio')) destination = 6;
      else if (type.contains('explore') || type.contains('heritage')) destination = 2;
      if (destination != null && widget.onOpenSection != null) {
        Navigator.of(context).pop();
        widget.onOpenSection!(destination);
        return;
      }

      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => _SocialNotificationDetail(item: row),
      ));
      if (mounted) await refresh();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open this notification.')));
    }
  }

  Future<void> openChat(Map<String, dynamic> row) async {
    final other = row['sender_id'] == uid ? row['recipient_id'] : row['sender_id'];
    try {
      final conversation = await db.from('direct_conversations').select('id')
        .or('and(user_one.eq.$uid,user_two.eq.$other),and(user_one.eq.$other,user_two.eq.$uid)').maybeSingle();
      if (conversation == null) throw StateError('Conversation not ready');
      final id = conversation['id'];
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _ChatPage(
        conversationId: id.toString(), isGroup: false,
      )));
      await refresh();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Conversation unavailable.')));
    }
  }

  Future<void> openGroup(Map<String, dynamic> row) async {
    final id = row['id'].toString();
    try {
      final member = await db.from('community_group_members').select('member_role').eq('group_id', id).eq('user_id', uid).maybeSingle();
      if (member == null) {
        await requestGroupJoin(row);
        return;
      }
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _ChatPage(conversationId: id, isGroup: true)));
      await refresh();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open group.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (error != null) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(error!), TextButton(onPressed: refresh, child: const Text('Retry')),
    ]));
    return RefreshIndicator(onRefresh: refresh, child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
      if (rows.isEmpty && (widget.kind != 'groups' || joinRequests.isEmpty)) const Padding(padding: EdgeInsets.all(20), child: Text('Nothing here yet.')),
      if (widget.kind == 'groups' && joinRequests.isNotEmpty) ...[
        const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Your group requests', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
        for (final request in joinRequests)
          Card(child: ListTile(
            leading: const Icon(Icons.hourglass_top_outlined),
            title: Text((request['community_groups'] is Map ? (request['community_groups'] as Map)['name'] : null)?.toString() ?? 'Community group'),
            subtitle: Text('Request status: ${request['status']}'),
            trailing: Text((request['status'] ?? '').toString().toUpperCase()),
          )),
        const Divider(height: 24),
        const Text('Discover groups', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      ],
      for (final row in rows)
        Card(child: ListTile(
          title: Text((widget.kind == 'blocked' ? (blockedNames[row['blocked_id'].toString()] ?? 'Blocked member') : (row['display_name'] ?? row['name'] ?? row['title'] ?? row['intro_message'] ?? 'Message request')).toString()),
          subtitle: Text((row['bio'] ?? row['description'] ?? row['body'] ?? row['username'] ?? row['status'] ?? '').toString()),
          onTap: widget.kind == 'groups' ? () => openGroup(row) : widget.kind == 'messages' && row['status'] == 'accepted' ? () => openChat(row) : widget.kind == 'notifications' ? () => openNotification(row) : null,
          trailing: widget.kind == 'discover'
            ? Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(tooltip: 'Request message', icon: const Icon(Icons.mail_outline), onPressed: () => request(row)),
                PopupMenuButton<String>(onSelected: (v) { if (v == 'report') reportMember(row); if (v == 'block') blockMember(row); }, itemBuilder: (_) => const [
                  PopupMenuItem(value: 'report', child: Text('Report member')),
                  PopupMenuItem(value: 'block', child: Text('Block member')),
                ]),
              ])
            : widget.kind == 'messages' && row['recipient_id'] == uid && row['status'] == 'pending'
              ? PopupMenuButton<String>(onSelected: (v) => respond(row, v), itemBuilder: (_) => const [
                  PopupMenuItem(value: 'accepted', child: Text('Accept')),
                  PopupMenuItem(value: 'declined', child: Text('Decline')),
                ])
              : widget.kind == 'messages' && row['sender_id'] == uid && row['status'] == 'pending'
              ? IconButton(tooltip: 'Cancel request', icon: const Icon(Icons.cancel_outlined), onPressed: () => respond(row, 'cancelled'))
              : widget.kind == 'notifications' && row['is_read'] != true ? const Icon(Icons.mark_email_unread_outlined) : widget.kind == 'notifications' ? const Icon(Icons.mark_email_read_outlined) : widget.kind == 'blocked' ? TextButton(onPressed: () => unblockMember(row), child: const Text('Unblock')) : null,
        )),
    ]));
  }
}

class _ChatPage extends StatefulWidget {
  const _ChatPage({required this.conversationId, required this.isGroup});
  final String conversationId;
  final bool isGroup;
  @override
  State<_ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<_ChatPage> {
  final input = TextEditingController();
  List<Map<String, dynamic>> messages = [];
  bool loading = true;
  bool sending = false;
  String? error;
  SupabaseClient get db => Supabase.instance.client;
  String get table => widget.isGroup ? 'community_group_messages' : 'direct_messages';
  String get column => widget.isGroup ? 'group_id' : 'conversation_id';
  @override
  void initState() { super.initState(); load(); }
  @override
  void dispose() { input.dispose(); super.dispose(); }

  Future<void> load() async {
    try {
      final rows = await db.from(table).select('id,sender_id,body,created_at')
        .eq(column, widget.conversationId).order('created_at', ascending: false).limit(100);
      if (mounted) setState(() { messages = List<Map<String, dynamic>>.from(rows); loading = false; error = null; });
    } catch (_) {
      if (mounted) setState(() { loading = false; error = 'Could not load messages.'; });
    }
  }

  Future<void> send() async {
    final body = input.text.trim();
    if (body.isEmpty || sending) return;
    setState(() => sending = true);
    try {
      await db.from(table).insert({column: widget.conversationId, 'sender_id': db.auth.currentUser!.id, 'body': body});
      input.clear();
      await load();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Message could not be sent.')));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.isGroup ? 'Group chat' : 'Direct messages'),
      actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh))]),
    body: Column(children: [
      Expanded(child: loading ? const Center(child: CircularProgressIndicator())
        : error != null ? Center(child: Text(error!))
        : ListView.builder(reverse: true, itemCount: messages.length, itemBuilder: (context, i) {
          final row = messages[i];
          final mine = row['sender_id'] == db.auth.currentUser?.id;
          return Align(alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
            child: Card(child: Padding(padding: const EdgeInsets.all(12), child: Text(row['body'].toString()))));
        })),
      SafeArea(top: false, child: Padding(padding: const EdgeInsets.all(8), child: Row(children: [
        Expanded(child: TextField(controller: input, maxLength: 4000, decoration: const InputDecoration(hintText: 'Write a message', counterText: ''))),
        IconButton(onPressed: sending ? null : send, icon: const Icon(Icons.send)),
      ]))),
    ]),
  );
}


class _SocialNotificationDetail extends StatelessWidget {
  const _SocialNotificationDetail({required this.item});
  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Notification')),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      Text(item['title']?.toString() ?? 'Bakenye update',
        style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 12),
      Text(item['body']?.toString() ?? ''),
    ]),
  );
}

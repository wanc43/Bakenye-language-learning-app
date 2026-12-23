import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SocialHubPage extends StatefulWidget {
  const SocialHubPage({super.key, required this.supabaseConfigured});
  final bool supabaseConfigured;
  @override
  State<SocialHubPage> createState() => _SocialHubPageState();
}

class _SocialHubPageState extends State<SocialHubPage> {
  SupabaseClient get db => Supabase.instance.client;
  String get uid => db.auth.currentUser!.id;
  Map<String, dynamic>? profile;
  String? error;
  bool busy = false;
  bool get signedIn => widget.supabaseConfigured && db.auth.currentUser != null;

  @override
  void initState() {
    super.initState();
    if (signedIn) loadProfile();
  }

  Future<void> loadProfile() async {
    try {
      final row = await db.from('member_profiles').select().eq('user_id', uid).maybeSingle();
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
    String? validation;
    final saved = await showDialog<bool>(context: context, builder: (dialog) =>
      StatefulBuilder(builder: (context, update) => AlertDialog(
        title: const Text('Edit member profile'),
        content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, maxLength: 40, decoration: const InputDecoration(labelText: 'Display name')),
          TextField(controller: username, maxLength: 24, decoration: const InputDecoration(labelText: 'Username', prefixText: '@')),
          TextField(controller: bio, maxLength: 240, maxLines: 3, decoration: const InputDecoration(labelText: 'Bio')),
          SwitchListTile(value: discoverable, onChanged: (v) => update(() => discoverable = v),
            title: const Text('Allow discovery'), subtitle: const Text('Show your profile to other members.')),
          const Text('Avoid sharing private contact details or your home address.'),
          if (validation != null) Text(validation!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            if (name.text.trim().isEmpty || !RegExp(r'^[a-z0-9_]{3,24}$').hasMatch(username.text.trim().toLowerCase())) {
              update(() => validation = 'Enter a name and a valid username (3–24 letters, digits or underscores).');
              return;
            }
            Navigator.pop(dialog, true);
          }, child: const Text('Save')),
        ],
      )));
    if (saved == true && mounted) {
      try {
        await db.from('member_profiles').update({
          'display_name': name.text.trim(), 'username': username.text.trim().toLowerCase(),
          'bio': bio.text.trim(), 'is_discoverable': discoverable,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('user_id', uid);
        await loadProfile();
        notice('Profile updated.');
      } on PostgrestException catch (e) {
        notice(e.code == '23505' ? 'Username already taken.' : 'Could not save profile.');
      } catch (_) { notice('Could not save profile.'); }
    }
    name.dispose(); username.dispose(); bio.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!signedIn) return const Center(child: Text('Sign in to access the adult community.'));
    return DefaultTabController(length: 4, child: Column(children: [
      ListTile(
        leading: const CircleAvatar(child: Icon(Icons.person_outline)),
        title: Text(profile?['display_name']?.toString() ?? 'Member profile'),
        subtitle: Text(error ?? (profile?['is_discoverable'] == true ? 'Discoverable' : 'Private profile')),
        trailing: IconButton(onPressed: editProfile, icon: const Icon(Icons.edit_outlined)),
      ),
      const TabBar(isScrollable: true, tabs: [
        Tab(text: 'Discover'), Tab(text: 'Messages'), Tab(text: 'Groups'), Tab(text: 'Status'),
      ]),
      Expanded(child: TabBarView(children: [
        _SocialList(kind: 'discover'), _SocialList(kind: 'messages'),
        _SocialList(kind: 'groups'), _SocialList(kind: 'status'),
      ])),
    ]));
  }
}

class _SocialList extends StatefulWidget {
  const _SocialList({required this.kind});
  final String kind;
  @override
  State<_SocialList> createState() => _SocialListState();
}

class _SocialListState extends State<_SocialList> {
  SupabaseClient get db => Supabase.instance.client;
  String get uid => db.auth.currentUser!.id;
  List<Map<String, dynamic>> rows = [];
  bool loading = true;
  String? error;

  @override
  void initState() { super.initState(); refresh(); }

  Future<void> refresh() async {
    if (mounted) setState(() { loading = true; error = null; });
    try {
      List<dynamic> data;
      switch (widget.kind) {
        case 'discover':
          data = await db.from('member_profiles').select('user_id,username,display_name,bio')
            .eq('is_discoverable', true).neq('user_id', uid).order('display_name').limit(100);
          break;
        case 'messages':
          data = await db.from('direct_message_requests').select().order('created_at', ascending: false).limit(100);
          break;
        case 'groups':
          data = await db.from('community_groups').select().eq('is_active', true).limit(100);
          break;
        default:
          data = await db.from('member_statuses').select().gt('expires_at', DateTime.now().toUtc().toIso8601String()).order('created_at', ascending: false).limit(100);
      }
      if (mounted) setState(() { rows = data.cast<Map<String, dynamic>>(); loading = false; });
    } catch (_) {
      if (mounted) setState(() { loading = false; error = 'Could not load community data. Check the backend and retry.'; });
    }
  }

  Future<void> action(Future<void> Function() work) async {
    try { await work(); await refresh(); }
    catch (_) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Action failed. Check permissions or try again.'))); }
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

  Future<void> create() async {
    final kind = widget.kind;
    final value = await prompt(kind == 'groups' ? 'Public group name (3–80 characters)' : 'Status (expires in 24 hours)', max: kind == 'groups' ? 80 : 500);
    if (value == null || !mounted) return;
    if (kind == 'groups') {
      if (value.length < 3) return;
      await action(() async {
        await db.from('community_groups').insert({'name': value, 'created_by': uid});
      });
    } else {
      await action(() async { await db.from('member_statuses').insert({'user_id': uid, 'body': value}); });
    }
  }

  Future<void> request(Map<String, dynamic> row) async {
    final message = await prompt('Message request');
    if (message == null || !mounted) return;
    await action(() async {
      await db.from('direct_message_requests').insert({'sender_id': uid, 'recipient_id': row['user_id'], 'message': message});
    });
  }

  Future<void> respond(Map<String, dynamic> row, String status) async {
    await action(() async {
      await db.from('direct_message_requests').update({'status': status}).eq('id', row['id']);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (error != null) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(error!), TextButton(onPressed: refresh, child: const Text('Retry')),
    ]));
    return RefreshIndicator(onRefresh: refresh, child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
      if (widget.kind == 'groups' || widget.kind == 'status')
        FilledButton.icon(onPressed: create, icon: const Icon(Icons.add), label: Text(widget.kind == 'groups' ? 'Create public group' : 'Post status')),
      if (rows.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Text('Nothing here yet.')),
      for (final row in rows)
        Card(child: ListTile(
          title: Text((row['display_name'] ?? row['name'] ?? row['body'] ?? row['message'] ?? 'Message request').toString()),
          subtitle: Text((row['bio'] ?? row['status'] ?? row['username'] ?? '').toString()),
          trailing: widget.kind == 'discover'
            ? IconButton(tooltip: 'Request message', icon: const Icon(Icons.mail_outline), onPressed: () => request(row))
            : widget.kind == 'messages' && row['recipient_id'] == uid && row['status'] == 'pending'
              ? PopupMenuButton<String>(onSelected: (v) => respond(row, v), itemBuilder: (_) => const [
                  PopupMenuItem(value: 'accepted', child: Text('Accept')),
                  PopupMenuItem(value: 'declined', child: Text('Decline')),
                ])
              : null,
        )),
    ]));
  }
}

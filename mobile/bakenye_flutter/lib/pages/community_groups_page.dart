import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CommunityGroupsPage extends StatefulWidget {
  const CommunityGroupsPage({super.key});
  @override
  State<CommunityGroupsPage> createState() => _CommunityGroupsPageState();
}

class _CommunityGroupsPageState extends State<CommunityGroupsPage> {
  late Future<_GroupsData> _future;
  @override
  void initState() { super.initState(); _future = _load(); }

  Future<_GroupsData> _load() async {
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return const _GroupsData();
    final profile = await db.from('profiles').select('role').eq('id', user.id).maybeSingle();
    final role = profile?['role']?.toString() ?? 'member';
    final admin = role == 'admin' || role == 'super_admin';
    final proposalQuery = db.from('community_group_proposals')
      .select('id,name,description,group_type,visibility,created_by,status');
    final proposalFuture = admin
      ? proposalQuery.eq('status', 'pending').order('created_at', ascending: false)
      : proposalQuery.eq('created_by', user.id).order('created_at', ascending: false);
    final result = await Future.wait<dynamic>([
      db.from('community_groups').select('id,name,description,visibility,group_type,is_active')
        .eq('is_active', true).order('created_at', ascending: false),
      proposalFuture,
      db.from('community_group_members').select('group_id,member_role').eq('user_id', user.id),
    ]);
    List<Map<String, dynamic>> rows(dynamic value) =>
      (value as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final memberships = rows(result[2]);
    return _GroupsData(
      groups: rows(result[0]), proposals: rows(result[1]),
      memberRoles: {for (final m in memberships) m['group_id'].toString(): m['member_role'].toString()},
      isAdmin: admin, isSuperAdmin: role == 'super_admin',
    );
  }

  void _refresh() => setState(() => _future = _load());
  void _notice(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _createGroup({bool official = false}) async {
    final name = TextEditingController();
    final description = TextEditingController();
    String type = 'community';
    String visibility = 'listed';
    final accepted = await showDialog<bool>(context: context, builder: (dialogContext) =>
      StatefulBuilder(builder: (context, setDialog) => AlertDialog(
        title: Text(official ? 'Create official group' : 'Propose a group'),
        content: SizedBox(width: 440, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, maxLength: 80, onChanged: (_) => setDialog(() {}),
            decoration: const InputDecoration(labelText: 'Group name')),
          TextField(controller: description, maxLength: 1000, minLines: 2, maxLines: 5,
            decoration: const InputDecoration(labelText: 'Purpose and description')),
          if (!official) DropdownButtonFormField<String>(
            value: type, decoration: const InputDecoration(labelText: 'Group type'),
            items: const [
              DropdownMenuItem(value: 'community', child: Text('Community group')),
              DropdownMenuItem(value: 'private', child: Text('Private group')),
              DropdownMenuItem(value: 'study', child: Text('Study group')),
            ],
            onChanged: (v) => setDialog(() { type = v ?? type; if (type == 'private') visibility = 'private'; }),
          ),
          DropdownButtonFormField<String>(
            value: visibility, decoration: const InputDecoration(labelText: 'Visibility'),
            items: const [
              DropdownMenuItem(value: 'listed', child: Text('Listed for members')),
              DropdownMenuItem(value: 'private', child: Text('Private / invite-only')),
            ],
            onChanged: (v) => setDialog(() => visibility = v ?? visibility),
          ),
          const SizedBox(height: 8),
          Text(official
            ? 'Official groups are created immediately by a super administrator.'
            : 'An administrator must approve this proposal. If approved, you become its moderator.',
            style: const TextStyle(fontSize: 12)),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: name.text.trim().length < 3 ? null : () => Navigator.pop(dialogContext, true),
            child: Text(official ? 'Create group' : 'Submit proposal')),
        ],
      )));
    if (accepted == true) {
      try {
        await Supabase.instance.client.rpc(
          official ? 'create_official_community_group' : 'submit_community_group_proposal',
          params: official
            ? {'p_name': name.text.trim(), 'p_description': description.text.trim(), 'p_visibility': visibility}
            : {'p_name': name.text.trim(), 'p_description': description.text.trim(), 'p_group_type': type, 'p_visibility': visibility},
        );
        _notice(official ? 'Official group created.' : 'Proposal sent for administrator approval.');
        _refresh();
      } catch (_) { _notice('Could not save the group. Check your permissions and try again.'); }
    }
    name.dispose(); description.dispose();
  }

  Future<void> _joinByInviteCode() async {
    final code = TextEditingController();
    final message = TextEditingController();
    final accepted = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Join a private group'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: code, maxLength: 10, textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Invite code')),
        TextField(controller: message, maxLength: 500, maxLines: 2,
          decoration: const InputDecoration(labelText: 'Message to moderators (optional)')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Request access')),
      ],
    ));
    if (accepted == true) {
      try {
        await Supabase.instance.client.rpc('request_community_group_join_by_code', params: {
          'p_invite_code': code.text.trim().toUpperCase(),
          'p_message': message.text.trim(),
        });
        _notice('Request sent. A group moderator will review it.');
        _refresh();
      } catch (_) { _notice('Invite code is invalid, expired or already used for a pending request.'); }
    }
    code.dispose();
    message.dispose();
  }

  Future<void> _reviewProposal(String id, bool approve) async {
    try {
      await Supabase.instance.client.rpc('review_community_group_proposal', params: {
        'p_proposal_id': id, 'p_approve': approve, 'p_review_note': '',
      });
      _notice(approve ? 'Group approved. Its creator is now a moderator.' : 'Proposal rejected.');
      _refresh();
    } catch (_) { _notice('The proposal could not be reviewed.'); }
  }

  @override
  Widget build(BuildContext context) {
    if (Supabase.instance.client.auth.currentUser == null) {
      return Scaffold(appBar: AppBar(title: const Text('Community groups')),
        body: const Center(child: Padding(padding: EdgeInsets.all(24),
          child: Text('Sign in with your verified adult account to browse or propose groups.', textAlign: TextAlign.center))));
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Community groups'),
        actions: [IconButton(onPressed: _refresh, tooltip: 'Refresh', icon: const Icon(Icons.refresh))]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _createGroup(), icon: const Icon(Icons.add), label: const Text('Propose group')),
      body: FutureBuilder<_GroupsData>(future: _future, builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return Center(child: TextButton(onPressed: _refresh, child: const Text('Retry')));
        final data = snapshot.data ?? const _GroupsData();
        return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
          Container(padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.primaryContainer, borderRadius: BorderRadius.circular(20)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('LEARN TOGETHER. STAY CONNECTED.',
                style: TextStyle(color: Theme.of(context).colorScheme.onPrimaryContainer, fontSize: 11, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text('Find your people.', style: TextStyle(color: Theme.of(context).colorScheme.onPrimaryContainer, fontSize: 24, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text('Join a study circle, connect with the community or propose a new group.',
                style: TextStyle(color: Theme.of(context).colorScheme.onPrimaryContainer)),
            ])),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _joinByInviteCode,
            icon: const Icon(Icons.key_outlined),
            label: const Text('Join with invite code'),
          ),
          if (data.isSuperAdmin) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(onPressed: () => _createGroup(official: true),
              icon: const Icon(Icons.verified_outlined), label: const Text('Create official group')),
          ],
          if (data.isAdmin) ...[
            const SizedBox(height: 20),
            Text('Proposals awaiting approval · ' + data.proposals.length.toString(),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            if (data.proposals.isEmpty) const _GroupEmpty('No group proposals are waiting for review.'),
            for (final p in data.proposals) _ProposalCard(
              proposal: p,
              onApprove: () => _reviewProposal(p['id'].toString(), true),
              onReject: () => _reviewProposal(p['id'].toString(), false)),
          ] else if (data.proposals.isNotEmpty) ...[
            const SizedBox(height: 20),
            const Text('Your group proposals', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            for (final p in data.proposals) Card(child: ListTile(
              leading: const Icon(Icons.hourglass_top), title: Text(p['name'].toString()),
              subtitle: Text(_typeLabel(p['group_type']) + ' · ' + p['status'].toString()))),
          ],
          const SizedBox(height: 22),
          Text('Available groups · ' + data.groups.length.toString(),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          if (data.groups.isEmpty) const _GroupEmpty('No listed groups are available yet. Propose one and help build the community.'),
          for (final group in data.groups) Card(child: ListTile(
            onTap: () async {
              await Navigator.push(context, MaterialPageRoute<void>(
                builder: (_) => CommunityGroupDetailPage(group: group, isAdmin: data.isAdmin)));
              if (mounted) _refresh();
            },
            leading: CircleAvatar(child: Icon(group['group_type'] == 'official'
              ? Icons.verified_outlined : group['group_type'] == 'study' ? Icons.school_outlined : Icons.groups_outlined)),
            title: Text(group['name'].toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(_typeLabel(group['group_type']) + ' · ' +
              (group['visibility'] == 'private' ? 'Private' : 'Listed') + '\n' + (group['description'] ?? '').toString(),
              maxLines: 3, overflow: TextOverflow.ellipsis),
            isThreeLine: true,
            trailing: Icon(data.memberRoles.containsKey(group['id'].toString()) ? Icons.shield_outlined : Icons.chevron_right),
          )),
        ]);
      }),
    );
  }
}

class CommunityGroupDetailPage extends StatefulWidget {
  const CommunityGroupDetailPage({super.key, required this.group, required this.isAdmin});
  final Map<String, dynamic> group;
  final bool isAdmin;
  @override
  State<CommunityGroupDetailPage> createState() => _CommunityGroupDetailPageState();
}

class _CommunityGroupDetailPageState extends State<CommunityGroupDetailPage> {
  late Future<_GroupDetail> _future;
  @override
  void initState() { super.initState(); _future = _load(); }

  Future<_GroupDetail> _load() async {
    final db = Supabase.instance.client;
    final uid = db.auth.currentUser!.id;
    final id = widget.group['id'].toString();
    final result = await Future.wait<dynamic>([
      db.from('community_group_members').select('user_id,member_role,joined_at').eq('group_id', id).order('joined_at'),
      db.from('community_group_join_requests').select('id,user_id,message,created_at')
        .eq('group_id', id).eq('status', 'pending').order('created_at'),
      db.from('community_group_members').select('member_role').eq('group_id', id).eq('user_id', uid).maybeSingle(),
    ]);
    List<Map<String, dynamic>> rows(dynamic v) => (v as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final own = result[2] as Map<String, dynamic>?;
    String? inviteCode;
    if (own != null || widget.isAdmin) {
      try {
        inviteCode = (await db.rpc('get_community_group_invite_code', params: {
          'p_group_id': id,
        })).toString();
      } catch (_) {}
    }
    return _GroupDetail(
      members: rows(result[0]),
      requests: rows(result[1]),
      role: own?['member_role']?.toString(),
      inviteCode: inviteCode,
    );
  }

  void _refresh() => setState(() => _future = _load());
  void _notice(String text) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text))); }

  Future<void> _requestJoin() async {
    final message = TextEditingController();
    final send = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Request to join'),
      content: TextField(controller: message, maxLength: 500, maxLines: 3,
        decoration: const InputDecoration(labelText: 'Message to moderators (optional)')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Send request')),
      ]));
    if (send == true) {
      try {
        await Supabase.instance.client.rpc('request_community_group_join', params: {
          'p_group_id': widget.group['id'], 'p_message': message.text.trim(),
        });
        _notice('Join request sent for moderator review.'); _refresh();
      } catch (_) { _notice('Could not send the join request. You may already be a member or have a pending request.'); }
    }
    message.dispose();
  }

  Future<void> _review(String id, bool approve) async {
    try {
      await Supabase.instance.client.rpc('review_community_group_join_request', params: {'p_request_id': id, 'p_approve': approve});
      _notice(approve ? 'Member approved.' : 'Request declined.'); _refresh();
    } catch (_) { _notice('Could not review this request.'); }
  }

  Future<void> _remove(String id) async {
    try {
      await Supabase.instance.client.rpc('remove_community_group_member', params: {'p_group_id': widget.group['id'], 'p_member_id': id});
      _notice('Member removed.'); _refresh();
    } catch (_) { _notice('Could not remove this member.'); }
  }

  Future<void> _leave() async {
    try {
      await Supabase.instance.client.rpc('leave_community_group', params: {'p_group_id': widget.group['id']});
      if (mounted) Navigator.pop(context);
    } catch (_) { _notice('Could not leave this group.'); }
  }

  Future<void> _archive() async {
    final confirm = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Archive group?'),
      content: const Text('The group will be removed from active listings. Its records will be retained.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Archive')),
      ]));
    if (confirm == true) {
      try {
        await Supabase.instance.client.rpc('archive_community_group', params: {'p_group_id': widget.group['id']});
        if (mounted) Navigator.pop(context);
      } catch (_) { _notice('Could not archive this group.'); }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.group['name'].toString(), overflow: TextOverflow.ellipsis),
      actions: [if (widget.isAdmin) IconButton(tooltip: 'Archive', onPressed: _archive, icon: const Icon(Icons.archive_outlined))]),
    body: FutureBuilder<_GroupDetail>(future: _future, builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) return Center(child: TextButton(onPressed: _refresh, child: const Text('Retry')));
      final data = snapshot.data ?? const _GroupDetail();
      final uid = Supabase.instance.client.auth.currentUser?.id;
      final member = data.role != null;
      final moderator = data.role == 'moderator' || data.role == 'manager';
      final canModerate = widget.isAdmin || moderator;
      return ListView(padding: const EdgeInsets.all(16), children: [
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, children: [
            Chip(label: Text(_typeLabel(widget.group['group_type']))),
            Chip(label: Text(widget.group['visibility'] == 'private' ? 'Private' : 'Listed')),
            if (moderator) const Chip(label: Text('Moderator')),
          ]),
          Text(widget.group['description']?.toString() ?? '', style: const TextStyle(height: 1.5)),
          const SizedBox(height: 8), Text(data.members.length.toString() + ' members'),
          if (data.inviteCode != null) ...[
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: SelectableText('Invite code: ' + data.inviteCode!,
                style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.2))),
              IconButton(tooltip: 'Copy invite code', icon: const Icon(Icons.copy),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: data.inviteCode!));
                  _notice('Invite code copied.');
                }),
            ]),
          ],
        ]))),
        if (!member) FilledButton.icon(onPressed: _requestJoin, icon: const Icon(Icons.group_add), label: const Text('Request to join')),
        if (member && !moderator) OutlinedButton.icon(onPressed: _leave, icon: const Icon(Icons.logout), label: const Text('Leave group')),
        if (canModerate) ...[
          const SizedBox(height: 20),
          Text('Join requests · ' + data.requests.length.toString(), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          if (data.requests.isEmpty) const _GroupEmpty('No pending join requests.'),
          for (final r in data.requests) Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Member ' + r['user_id'].toString().substring(0, 8), style: const TextStyle(fontWeight: FontWeight.bold)),
            if ((r['message'] ?? '').toString().isNotEmpty) Text(r['message'].toString()),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => _review(r['id'].toString(), false), child: const Text('Decline'))),
              const SizedBox(width: 8),
              Expanded(child: FilledButton(onPressed: () => _review(r['id'].toString(), true), child: const Text('Approve'))),
            ]),
          ]))),
        ],
        const SizedBox(height: 20),
        Text('Members · ' + data.members.length.toString(), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        for (final m in data.members) ListTile(
          leading: CircleAvatar(child: Icon(m['member_role'] == 'moderator' ? Icons.shield_outlined : Icons.person_outline)),
          title: Text(m['user_id'] == uid ? 'You' : 'Member ' + m['user_id'].toString().substring(0, 8)),
          subtitle: Text(m['member_role'].toString()),
          trailing: canModerate && m['user_id'] != uid &&
            (widget.isAdmin || m['member_role'] == 'member')
            ? IconButton(tooltip: 'Remove member', onPressed: () => _remove(m['user_id'].toString()),
                icon: const Icon(Icons.person_remove_outlined)) : null,
        ),
        if (widget.isAdmin) ...[
          const SizedBox(height: 16),
          OutlinedButton.icon(onPressed: _archive, icon: const Icon(Icons.archive_outlined), label: const Text('Archive group')),
        ],
      ]);
    }),
  );
}

class _GroupsData {
  const _GroupsData({this.groups = const [], this.proposals = const [], this.memberRoles = const {}, this.isAdmin = false, this.isSuperAdmin = false});
  final List<Map<String, dynamic>> groups;
  final List<Map<String, dynamic>> proposals;
  final Map<String, String> memberRoles;
  final bool isAdmin;
  final bool isSuperAdmin;
}
class _GroupDetail {
  const _GroupDetail({this.members = const [], this.requests = const [], this.role, this.inviteCode});
  final List<Map<String, dynamic>> members;
  final List<Map<String, dynamic>> requests;
  final String? role;
  final String? inviteCode;
}
class _ProposalCard extends StatelessWidget {
  const _ProposalCard({required this.proposal, required this.onApprove, required this.onReject});
  final Map<String, dynamic> proposal;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(proposal['name'].toString(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
    Text(_typeLabel(proposal['group_type']) + ' · ' + proposal['visibility'].toString()),
    const SizedBox(height: 6), Text(proposal['description']?.toString() ?? ''),
    const SizedBox(height: 8),
    Row(children: [
      Expanded(child: OutlinedButton(onPressed: onReject, child: const Text('Reject'))),
      const SizedBox(width: 8),
      Expanded(child: FilledButton(onPressed: onApprove, child: const Text('Approve & create'))),
    ]),
  ])));
}
class _GroupEmpty extends StatelessWidget {
  const _GroupEmpty(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(message, style: const TextStyle(height: 1.45))));
}
String _typeLabel(dynamic value) => switch (value?.toString()) {
  'official' => 'Official group',
  'private' => 'Private group',
  'study' => 'Study group',
  _ => 'Community group',
};

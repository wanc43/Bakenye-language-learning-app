import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const memberSafetyReportReasons = <String>[
  'harassment',
  'bullying',
  'hate',
  'sexual_content',
  'self_harm',
  'underage_safety',
  'spam',
  'scam',
  'privacy',
  'other',
];

bool isMemberOnline({
  required bool showOnlineStatus,
  required String? lastSeenAt,
  DateTime? now,
}) {
  if (!showOnlineStatus) return false;
  final lastSeen = DateTime.tryParse(lastSeenAt ?? '');
  if (lastSeen == null) return false;
  final age = (now ?? DateTime.now()).toUtc().difference(lastSeen.toUtc());
  return !age.isNegative && age <= const Duration(minutes: 2);
}

class MembersPage extends StatefulWidget {
  const MembersPage({super.key});

  @override
  State<MembersPage> createState() => _MembersPageState();
}

class _MembersPageState extends State<MembersPage> {
  static const int _pageSize = 24;
  final TextEditingController _search = TextEditingController();
  final ScrollController _scroll = ScrollController();
  SupabaseClient get db => Supabase.instance.client;
  String get uid => db.auth.currentUser!.id;

  List<Map<String, dynamic>> _members = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;
  Timer? _searchDebounce;
  Timer? _presenceRefreshTimer;
  int _requestNumber = 0;

  @override
  void initState() {
    super.initState();
    _search.addListener(_onSearchChanged);
    _scroll.addListener(_onScroll);
    _load(reset: true);
    _presenceRefreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _refreshPresence(),
    );
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _presenceRefreshTimer?.cancel();
    _search.removeListener(_onSearchChanged);
    _scroll.removeListener(_onScroll);
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _load(reset: true);
    });
  }

  void _onScroll() {
    if (!_scroll.hasClients || _loading || _loadingMore || !_hasMore) return;
    if (_scroll.position.extentAfter < 420) _loadMore();
  }

  Future<void> _load({required bool reset}) async {
    if (!mounted || (!reset && (_loadingMore || !_hasMore))) return;
    final requestNumber = ++_requestNumber;
    final offset = reset ? 0 : _members.length;
    setState(() {
      if (reset) {
        _loading = true;
        _error = null;
      } else {
        _loadingMore = true;
      }
    });

    try {
      dynamic query = db
          .from('member_profiles')
          .select('user_id,username,display_name,bio,interests,location_label,avatar_path,show_online_status')
          .eq('is_discoverable', true)
          .neq('user_id', uid);

      final term = _search.text.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_ -]'), ' ');
      if (term.isNotEmpty) {
        final pattern = '%${term.replaceAll(RegExp(r'\s+'), ' ').trim()}%';
        query = query.or('username.ilike.$pattern,display_name.ilike.$pattern');
      }

      final result = await query
          .order('display_name', ascending: true)
          .order('user_id', ascending: true)
          .range(offset, offset + _pageSize - 1);

      final page = (result as List)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList(growable: false);

      // Presence is stored separately and RLS only returns timestamps for
      // members who explicitly enabled online-status sharing.
      for (final member in page) {
        member['last_seen_at'] = null;
      }
      final presenceIds = page
          .where((member) => member['show_online_status'] == true)
          .map((member) => member['user_id'])
          .toList();
      if (presenceIds.isNotEmpty) {
        try {
          final presenceRows = await db
              .from('member_presence')
              .select('user_id,last_seen_at')
              .inFilter('user_id', presenceIds);
          final presenceById = <String, dynamic>{
            for (final row in presenceRows)
              row['user_id'].toString(): row['last_seen_at'],
          };
          for (final member in page) {
            member['last_seen_at'] = presenceById[member['user_id'].toString()];
          }
        } catch (_) {
          // A missing presence record simply renders the member as offline.
        }
      }

      if (!mounted || requestNumber != _requestNumber) return;
      setState(() {
        if (reset) {
          _members = page;
        } else {
          _members.addAll(page);
        }
        _hasMore = page.length == _pageSize;
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted || requestNumber != _requestNumber) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = reset ? 'Members could not be loaded. Check your connection and retry.' : null;
      });
    }
  }

  Future<void> _loadMore() => _load(reset: false);

  Future<void> _refreshPresence() async {
    if (!mounted || _members.isEmpty) return;
    final presenceIds = _members
        .where((member) => member['show_online_status'] == true)
        .map((member) => member['user_id'])
        .toList();
    if (presenceIds.isEmpty) {
      setState(() {});
      return;
    }
    try {
      final presenceRows = await db
          .from('member_presence')
          .select('user_id,last_seen_at')
          .inFilter('user_id', presenceIds);
      final presenceById = <String, dynamic>{
        for (final row in presenceRows)
          row['user_id'].toString(): row['last_seen_at'],
      };
      if (!mounted) return;
      setState(() {
        for (final member in _members) {
          if (member['show_online_status'] == true) {
            member['last_seen_at'] =
                presenceById[member['user_id'].toString()];
          }
        }
      });
    } catch (_) {
      // Keep the last known presence when a transient refresh fails.
      if (mounted) setState(() {});
    }
  }

  void _notice(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _messageMember(Map<String, dynamic> member) async {
    final controller = TextEditingController();
    final message = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Message ${member['display_name']}'),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 2,
          maxLines: 4,
          maxLength: 500,
          decoration: const InputDecoration(
            labelText: 'Introduce yourself',
            hintText: 'Write a short message request…',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final value = controller.text.trim();
              if (value.isNotEmpty) Navigator.pop(dialogContext, value);
            },
            child: const Text('Send request'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (message == null || message.isEmpty || !mounted) return;
    try {
      await db.from('direct_message_requests').insert({
        'sender_id': uid,
        'recipient_id': member['user_id'],
        'intro_message': message,
      });
      _notice('Message request sent.');
    } on PostgrestException catch (error) {
      _notice(error.code == '23505'
          ? 'A message request already exists.'
          : 'Message request could not be sent. Check your permissions.');
    } catch (_) {
      _notice('Message request could not be sent. Try again.');
    }
  }

  Future<void> _blockMember(Map<String, dynamic> member) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Block this member?'),
        content: const Text('They will no longer be able to contact you through supported community messaging.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Block')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await db.from('user_blocks').insert({
        'blocker_id': uid,
        'blocked_id': member['user_id'],
      });
      _notice('Member blocked.');
      await _load(reset: true);
    } catch (_) {
      _notice('Member could not be blocked. They may already be blocked.');
    }
  }

  Future<void> _reportMember(Map<String, dynamic> member) async {
    const reasons = memberSafetyReportReasons;
    String reason = 'harassment';
    final details = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text('Report ${member['display_name']}'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: reason,
                  items: reasons.map((value) => DropdownMenuItem(
                    value: value,
                    child: Text(value.replaceAll('_', ' ')),
                  )).toList(),
                  onChanged: (value) {
                    if (value != null) update(() => reason = value);
                  },
                  decoration: const InputDecoration(labelText: 'Reason'),
                ),
                TextField(
                  controller: details,
                  maxLength: 2000,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Details (optional)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Submit report')),
          ],
        ),
      ),
    );
    if (submitted == true && mounted) {
      try {
        await db.from('user_safety_reports').insert({
          'reporter_id': uid,
          'reported_user_id': member['user_id'],
          'reason': reason,
          'details': details.text.trim(),
        });
        _notice('Report submitted to the moderation team.');
      } catch (_) {
        _notice('Report could not be submitted. Try again.');
      }
    }
    details.dispose();
  }

  Future<void> _openProfile(Map<String, dynamic> member) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => MemberProfilePage(
        member: member,
        onMessage: () => _messageMember(member),
        onBlock: () => _blockMember(member),
        onReport: () => _reportMember(member),
      ),
    ));
  }

  bool _isOnline(Map<String, dynamic> member) => isMemberOnline(
        showOnlineStatus: member['show_online_status'] == true,
        lastSeenAt: member['last_seen_at']?.toString(),
      );

  Widget _memberTile(Map<String, dynamic> member) {
    final path = member['avatar_path']?.toString();
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        leading: MemberAvatar(path: path, radius: 25),
        title: Text(
          member['display_name']?.toString() ?? 'Bakenye member',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('@${member['username'] ?? 'member'}'),
            if ((member['bio'] ?? '').toString().trim().isNotEmpty)
              Text(member['bio'].toString(), maxLines: 2, overflow: TextOverflow.ellipsis),
            if (member['show_online_status'] == true)
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Row(children: [
                  _OnlineDot(online: _isOnline(member)),
                  const SizedBox(width: 5),
                  Text(
                    _isOnline(member) ? 'Online now' : 'Offline',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ]),
              ),
          ],
        ),
        isThreeLine: true,
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => _openProfile(member),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search by name or username',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () => _search.clear(),
                      icon: const Icon(Icons.close_rounded),
                    ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
              filled: true,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
          child: Row(
            children: [
              Icon(Icons.people_alt_outlined, size: 17, color: colors.onSurfaceVariant),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Discoverable members · profiles are shown according to privacy settings',
                  style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
                ),
              ),
              IconButton(
                tooltip: 'Refresh members',
                onPressed: () => _load(reset: true),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!, textAlign: TextAlign.center),
                            const SizedBox(height: 8),
                            FilledButton.tonalIcon(
                              onPressed: () => _load(reset: true),
                              icon: const Icon(Icons.refresh),
                              label: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: () => _load(reset: true),
                      child: ListView.builder(
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(14, 2, 14, 20),
                        itemCount: _members.isEmpty ? 1 : _members.length + (_hasMore ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (_members.isEmpty) {
                            return SizedBox(
                              height: 220,
                              child: Center(
                                child: Text(
                                  _search.text.trim().isEmpty
                                      ? 'No discoverable members yet.'
                                      : 'No members match that search.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: colors.onSurfaceVariant),
                                ),
                              ),
                            );
                          }
                          if (index < _members.length) return _memberTile(_members[index]);
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Center(
                              child: _loadingMore
                                  ? const CircularProgressIndicator()
                                  : OutlinedButton.icon(
                                      onPressed: _hasMore ? _loadMore : null,
                                      icon: const Icon(Icons.expand_more),
                                      label: const Text('Load more members'),
                                    ),
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }
}

class MemberProfilePage extends StatelessWidget {
  const MemberProfilePage({
    super.key,
    required this.member,
    required this.onMessage,
    required this.onBlock,
    required this.onReport,
  });

  final Map<String, dynamic> member;
  final Future<void> Function() onMessage;
  final Future<void> Function() onBlock;
  final Future<void> Function() onReport;

  bool get _isOnline => isMemberOnline(
        showOnlineStatus: member['show_online_status'] == true,
        lastSeenAt: member['last_seen_at']?.toString(),
      );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final interests = (member['interests'] as List?)?.map((value) => value.toString()).toList() ?? const <String>[];
    final bio = member['bio']?.toString().trim() ?? '';
    final location = member['location_label']?.toString().trim() ?? '';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Member profile'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Profile actions',
            onSelected: (value) {
              if (value == 'report') onReport();
              if (value == 'block') onBlock();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'report', child: ListTile(leading: Icon(Icons.flag_outlined), title: Text('Report member'))),
              PopupMenuItem(value: 'block', child: ListTile(leading: Icon(Icons.block_outlined), title: Text('Block member'))),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 32),
        children: [
          Center(child: MemberAvatar(path: member['avatar_path']?.toString(), radius: 58)),
          const SizedBox(height: 16),
          Center(
            child: Text(
              member['display_name']?.toString() ?? 'Bakenye member',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 4),
          Center(child: Text('@${member['username'] ?? 'member'}', style: TextStyle(color: colors.onSurfaceVariant))),
          if (member['show_online_status'] == true) ...[
            const SizedBox(height: 10),
            Center(child: Row(mainAxisSize: MainAxisSize.min, children: [
              _OnlineDot(online: _isOnline),
              const SizedBox(width: 6),
              Text(_isOnline ? 'Online now' : 'Offline', style: const TextStyle(fontWeight: FontWeight.w600)),
            ])),
          ],
          const SizedBox(height: 22),
          FilledButton.icon(
            onPressed: () => onMessage(),
            icon: const Icon(Icons.mail_outline_rounded),
            label: const Text('Send message request'),
          ),
          const SizedBox(height: 22),
          if (bio.isNotEmpty) ...[
            Text('ABOUT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.2, color: colors.primary)),
            const SizedBox(height: 7),
            Text(bio, style: const TextStyle(height: 1.55)),
            const SizedBox(height: 20),
          ],
          if (interests.isNotEmpty) ...[
            Text('INTERESTS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.2, color: colors.primary)),
            const SizedBox(height: 9),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: interests.map((value) => Chip(label: Text(value))).toList(),
            ),
            const SizedBox(height: 20),
          ],
          if (location.isNotEmpty) ...[
            Text('LOCATION', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.2, color: colors.primary)),
            const SizedBox(height: 7),
            Row(children: [
              const Icon(Icons.location_on_outlined, size: 18),
              const SizedBox(width: 7),
              Expanded(child: Text(location)),
            ]),
          ],
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(13),
              child: Row(
                children: [
                  const Icon(Icons.verified_user_outlined),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Member visibility and contact are controlled by Bakenye privacy and consent settings.',
                      style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class MemberAvatar extends StatefulWidget {
  const MemberAvatar({super.key, required this.path, this.radius = 24});

  final String? path;
  final double radius;

  @override
  State<MemberAvatar> createState() => _MemberAvatarState();
}

class _MemberAvatarState extends State<MemberAvatar> {
  Future<String?>? _url;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant MemberAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) _load();
  }

  void _load() {
    final path = widget.path;
    if (path == null || path.isEmpty) {
      _url = Future.value(null);
      return;
    }
    _url = Supabase.instance.client.storage
        .from('member-avatars')
        .createSignedUrl(path, 3600)
        .then<String?>((value) => value)
        .catchError((_) => null);
  }

  @override
  Widget build(BuildContext context) {
    final diameter = widget.radius * 2;
    return FutureBuilder<String?>(
      future: _url,
      builder: (context, snapshot) {
        final url = snapshot.data;
        if (url == null || url.isEmpty) {
          return CircleAvatar(
            radius: widget.radius,
            child: Icon(Icons.person_outline_rounded, size: widget.radius),
          );
        }
        return ClipOval(
          child: Image.network(
            url,
            width: diameter,
            height: diameter,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => CircleAvatar(
              radius: widget.radius,
              child: Icon(Icons.person_outline_rounded, size: widget.radius),
            ),
          ),
        );
      },
    );
  }
}

class _OnlineDot extends StatelessWidget {
  const _OnlineDot({required this.online});

  final bool online;

  @override
  Widget build(BuildContext context) => Container(
    width: 9,
    height: 9,
    decoration: BoxDecoration(
      color: online ? const Color(0xFF22C55E) : Theme.of(context).colorScheme.outline,
      shape: BoxShape.circle,
    ),
  );
}

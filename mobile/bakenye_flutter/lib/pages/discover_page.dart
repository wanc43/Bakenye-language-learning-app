import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/adult_presence_service.dart';

class DiscoverPage extends StatefulWidget {
  const DiscoverPage({super.key});

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  static const _pageSize = 20;

  final _search = TextEditingController();
  final _scroll = ScrollController();
  final List<Map<String, dynamic>> _members = [];

  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;
  int _offset = 0;

  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_handleScroll);
    _loadMembers(reset: true);
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (!_scroll.hasClients || _loading || _loadingMore || !_hasMore) return;
    if (_scroll.position.extentAfter < 320) {
      _loadMembers();
    }
  }

  String get _safeSearchTerm => _search.text
      .trim()
      .replaceAll(RegExp(r'[^a-zA-Z0-9_ ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  Future<void> _loadMembers({bool reset = false}) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      setState(() {
        _loading = false;
        _error = 'Sign in to discover community members.';
      });
      return;
    }

    if (reset) {
      setState(() {
        _loading = true;
        _loadingMore = false;
        _error = null;
        _offset = 0;
        _hasMore = true;
        _members.clear();
      });
    } else {
      if (!_hasMore || _loadingMore) return;
      setState(() => _loadingMore = true);
    }

    try {
      final term = _safeSearchTerm;
      final base = _client
          .from('discoverable_profiles')
          .select(
            'user_id,username,display_name,bio,location_label,interests,show_online_status,created_at',
          )
          .neq('user_id', user.id);

      final rows = term.isEmpty
          ? await base
              .order('username')
              .range(_offset, _offset + _pageSize - 1)
          : await base
              .or('username.ilike.%$term%,display_name.ilike.%$term%')
              .order('username')
              .range(_offset, _offset + _pageSize - 1);

      final page = rows.map((row) => Map<String, dynamic>.from(row)).toList();
      if (!mounted) return;
      setState(() {
        _members.addAll(page);
        _offset += page.length;
        _hasMore = page.length == _pageSize;
        _error = null;
      });
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'Could not load community members. Check your connection and retry.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }


  Future<void> _sendMessageRequest(String recipientId) async {
    final intro = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Request a conversation'),
        content: TextField(controller: intro, minLines: 3, maxLines: 5, maxLength: 500,
          decoration: const InputDecoration(labelText: 'Introduce yourself', border: OutlineInputBorder())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: intro.text.trim().isEmpty ? null : () => Navigator.pop(dialogContext, true), child: const Text('Send request')),
        ],
      ),
    );
    if (accepted == true) {
      try {
        await _client.from('direct_message_requests').insert({
          'sender_id': _client.auth.currentUser!.id,
          'recipient_id': recipientId,
          'intro_message': intro.text.trim(),
        });
        if (mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Request sent. They must accept before you can chat.')));
        }
      } on PostgrestException catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
      } catch (_) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not send request.')));
      }
    }
    intro.dispose();
  }

  Future<void> _blockMember(String targetId) async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Block member?'),
      content: const Text('Blocking prevents future requests and messages between you.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Block')),
      ],
    ));
    if (yes != true) return;
    try {
      await _client.from('user_blocks').insert({'blocker_id': _client.auth.currentUser!.id, 'blocked_id': targetId});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Member blocked.')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not block member.')));
    }
  }

  Future<void> _reportMember(String targetId) async {
    String reason = 'other';
    final details = TextEditingController();
    final submit = await showDialog<bool>(context: context, builder: (ctx) =>
      StatefulBuilder(builder: (ctx, setDialog) => AlertDialog(
        title: const Text('Report member'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(
            value: reason,
            items: const [
              DropdownMenuItem(value: 'harassment', child: Text('Harassment')),
              DropdownMenuItem(value: 'bullying', child: Text('Bullying')),
              DropdownMenuItem(value: 'hate', child: Text('Hateful content')),
              DropdownMenuItem(value: 'sexual_content', child: Text('Sexual content')),
              DropdownMenuItem(value: 'spam', child: Text('Spam or scam')),
              DropdownMenuItem(value: 'privacy', child: Text('Privacy concern')),
              DropdownMenuItem(value: 'underage_safety', child: Text('Youth safety')),
              DropdownMenuItem(value: 'other', child: Text('Other')),
            ],
            onChanged: (value) => setDialog(() => reason = value ?? reason),
          ),
          TextField(controller: details, maxLines: 3, maxLength: 2000,
            decoration: const InputDecoration(labelText: 'Details (optional)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Submit')),
        ],
      )),
    );
    if (submit == true) {
      try {
        await _client.from('user_safety_reports').insert({
          'reporter_id': _client.auth.currentUser!.id,
          'reported_user_id': targetId,
          'reason': reason,
          'details': details.text.trim(),
        });
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Report sent to the safety team.')));
      } catch (_) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not submit report.')));
      }
    }
    details.dispose();
  }

  void _showMember(Map<String, dynamic> member) {
    final name = member['display_name']?.toString() ?? 'Bakenye member';
    final username = member['username']?.toString() ?? '';
    final bio = member['bio']?.toString() ?? '';
    final location = member['location_label']?.toString() ?? '';
    final interests = member['interests'] is List
        ? (member['interests'] as List).map((item) => item.toString()).toList()
        : <String>[];

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    child: Text(_initials(name),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name,
                            style: const TextStyle(
                                fontSize: 19, fontWeight: FontWeight.bold)),
                        Text('@$username',
                            style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant)),
                      ],
                    ),
                  ),
                ],
              ),
              if (bio.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(bio, style: const TextStyle(height: 1.5)),
              ],
              if (location.isNotEmpty) ...[
                const SizedBox(height: 12),
                Row(children: [
                  const Icon(Icons.location_on_outlined, size: 18),
                  const SizedBox(width: 7),
                  Expanded(child: Text(location)),
                ]),
              ],
              if (interests.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text('Interests',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: interests.map((interest) => Chip(
                    label: Text(interest),
                    visualDensity: VisualDensity.compact,
                  )).toList(),
                ),
              ],
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () => _sendMessageRequest(member['user_id'].toString()),
                icon: const Icon(Icons.mark_chat_unread_outlined),
                label: const Text('Request to message'),
              ),
              Row(children: [
                TextButton.icon(onPressed: () => _blockMember(member['user_id'].toString()),
                  icon: const Icon(Icons.block_outlined), label: const Text('Block')),
                TextButton.icon(onPressed: () => _reportMember(member['user_id'].toString()),
                  icon: const Icon(Icons.flag_outlined), label: const Text('Report')),
              ]),
              const Text('Messages are private and only available after the recipient accepts your request.',
                style: TextStyle(fontSize: 12, height: 1.4)),
            ],
          ),
        ),
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    return parts.take(2).map((part) =>
        part.isEmpty ? '' : part.substring(0, 1).toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = _client.auth.currentUser != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Discover members')),
      body: !signedIn
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Sign in to discover Bakenye community members.',
                    textAlign: TextAlign.center),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _search,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _loadMembers(reset: true),
                        decoration: InputDecoration(
                          hintText: 'Search by name or username',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: IconButton(
                            tooltip: 'Search',
                            onPressed: () => _loadMembers(reset: true),
                            icon: const Icon(Icons.arrow_forward_rounded),
                          ),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Discovery is opt-in. Youth profiles are shown only to other youth; adult profiles are shown only to adults.',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _loading && _members.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : _error != null && _members.isEmpty
                          ? _emptyState(_error!, retry: true)
                          : _members.isEmpty
                              ? _emptyState(
                                  'No discoverable members found. Members must create a community profile and opt in to discovery.')
                              : RefreshIndicator(
                                  onRefresh: () =>
                                      _loadMembers(reset: true),
                                  child: ListView.separated(
                                    controller: _scroll,
                                    padding: const EdgeInsets.fromLTRB(
                                        16, 8, 16, 24),
                                    itemCount: _members.length +
                                        (_loadingMore ? 1 : 0),
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(height: 8),
                                    itemBuilder: (context, index) {
                                      if (index >= _members.length) {
                                        return const Padding(
                                          padding: EdgeInsets.all(16),
                                          child: Center(
                                              child:
                                                  CircularProgressIndicator()),
                                        );
                                      }
                                      final member = _members[index];
                                      final name = member['display_name']
                                              ?.toString() ??
                                          'Bakenye member';
                                      final username =
                                          member['username']?.toString() ?? '';
                                      final bio =
                                          member['bio']?.toString() ?? '';
                                      final location = member['location_label']
                                              ?.toString() ??
                                          '';
                                      return Card(
                                        child: ListTile(
                                          onTap: () => _showMember(member),
                                          leading: ValueListenableBuilder<Set<String>>(
                                            valueListenable: AdultPresenceService.instance.onlineUserIds,
                                            builder: (context, onlineIds, _) => Stack(
                                              clipBehavior: Clip.none,
                                              children: [
                                                CircleAvatar(child: Text(_initials(name))),
                                                if (member['show_online_status'] == true &&
                                                    onlineIds.contains(member['user_id'].toString()))
                                                  Positioned(right: -1, bottom: -1,
                                                    child: Container(width: 12, height: 12,
                                                      decoration: BoxDecoration(
                                                        color: Colors.green,
                                                        shape: BoxShape.circle,
                                                        border: Border.all(
                                                          color: Theme.of(context).colorScheme.surface,
                                                          width: 2,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          title: Text(name,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w700)),
                                          subtitle: Text([
                                            '@$username',
                                            if (bio.isNotEmpty) bio,
                                            if (location.isNotEmpty)
                                              location,
                                          ].join('\n'),
                                              maxLines: 3,
                                              overflow: TextOverflow.ellipsis),
                                          trailing: const Icon(
                                              Icons.chevron_right_rounded),
                                          isThreeLine: bio.isNotEmpty ||
                                              location.isNotEmpty,
                                        ),
                                      );
                                    },
                                  ),
                                ),
                ),
                if (_error != null && _members.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(_error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  ),
              ],
            ),
    );
  }

  Widget _emptyState(String message, {bool retry = false}) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.people_outline_rounded, size: 42),
              const SizedBox(height: 12),
              Text(message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(height: 1.5)),
              if (retry) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => _loadMembers(reset: true),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry'),
                ),
              ],
            ],
          ),
        ),
      );
}

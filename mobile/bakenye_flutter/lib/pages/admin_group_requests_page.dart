import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminGroupRequestsPage extends StatefulWidget {
  const AdminGroupRequestsPage({super.key, this.initialRequestId});
  final String? initialRequestId;

  @override
  State<AdminGroupRequestsPage> createState() => _AdminGroupRequestsPageState();
}

class _AdminGroupRequestsPageState extends State<AdminGroupRequestsPage> {
  late Future<List<Map<String, dynamic>>> _requests = _load();
  bool _busy = false;

  Future<List<Map<String, dynamic>>> _load() async {
    var query = Supabase.instance.client
        .from('community_group_join_requests')
        .select('id,group_id,user_id,message,status,created_at,community_groups(name)')
        .eq('status', 'pending');
    if (widget.initialRequestId != null && widget.initialRequestId!.isNotEmpty) {
      query = query.eq('id', widget.initialRequestId!);
    }
    final rows = await query.order('created_at').limit(100);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  void _refresh() => setState(() => _requests = _load());

  Future<void> _review(Map<String, dynamic> request, {required bool approve}) async {
    if (_busy) return;
    final db = Supabase.instance.client;
    if (db.auth.currentUser == null) return;
    setState(() => _busy = true);
    try {
      // The database function locks the request and performs membership creation
      // plus status transition in one transaction. A partial approval is impossible.
      await db.rpc('admin_review_community_group_join_request', params: {
        'p_request_id': request['id'],
        'p_approve': approve,
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(approve ? 'Member added to the group.' : 'Join request declined.'),
      ));
      _refresh();
    } on PostgrestException catch (error) {
      if (!mounted) return;
      final message = error.message.contains('already been reviewed')
          ? 'This request has already been reviewed. Refresh the list.'
          : error.message.contains('Administrator access required')
              ? 'Your account does not have administrator permission.'
              : 'Could not review this request. Please retry.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Could not review this request. Check your connection and retry.'),
        ));
        _refresh();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(
    future: _requests,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Group requests could not be loaded.'),
          TextButton(onPressed: _refresh, child: const Text('Retry')),
        ]));
      }
      final requests = snapshot.data ?? [];
      if (requests.isEmpty) {
        return RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: ListView(physics: const AlwaysScrollableScrollPhysics(), children: const [
            SizedBox(height: 100),
            Center(child: Text('No group join requests are waiting for review.')),
          ]),
        );
      }
      return RefreshIndicator(
        onRefresh: () async => _refresh(),
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text('Pending group join requests · ${requests.length}',
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          for (final request in requests)
            Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text((request['community_groups'] is Map
                    ? (request['community_groups'] as Map)['name'] : null)?.toString() ?? 'Community group',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 6),
                Text(request['message']?.toString().isNotEmpty == true
                    ? request['message'].toString() : 'No message supplied.'),
                const SizedBox(height: 6),
                Text('Submitted ${request['created_at'] ?? ''}',
                  style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 10),
                Wrap(spacing: 8, children: [
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _review(request, approve: true),
                    icon: const Icon(Icons.check),
                    label: const Text('Approve & add member'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _review(request, approve: false),
                    icon: const Icon(Icons.close),
                    label: const Text('Decline'),
                  ),
                ]),
              ],
            ))),
        ]),
      );
    },
  );
}

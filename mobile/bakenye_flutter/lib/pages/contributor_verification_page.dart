import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ContributorVerificationPage extends StatefulWidget {
  const ContributorVerificationPage({super.key});

  @override
  State<ContributorVerificationPage> createState() =>
      _ContributorVerificationPageState();
}

class _ContributorVerificationPageState
    extends State<ContributorVerificationPage> {
  final _name = TextEditingController();
  final _experience = TextEditingController();
  final _references = TextEditingController();
  String _role = 'native_speaker';
  bool _saving = false;
  late Future<Map<String, dynamic>?> _request = _loadRequest();

  Future<Map<String, dynamic>?> _loadRequest() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return null;
    final row = await Supabase.instance.client
        .from('contributor_verification_requests')
        .select('id,display_name,contributor_role,experience_summary,community_references,status,reviewer_note,created_at')
        .eq('user_id', user.id)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  Future<void> _submit() async {
    if (_name.text.trim().length < 2 ||
        _experience.text.trim().length < 30) return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    setState(() => _saving = true);
    try {
      await Supabase.instance.client
          .from('contributor_verification_requests').insert({
        'user_id': user.id,
        'display_name': _name.text.trim(),
        'contributor_role': _role,
        'experience_summary': _experience.text.trim(),
        'community_references': _references.text.trim(),
      });
      if (!mounted) return;
      setState(() {
        _request = _loadRequest();
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Verification request submitted for review.')));
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Could not submit. You may already have a request under review.')));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _experience.dispose();
    _references.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Contributor verification')),
    body: FutureBuilder<Map<String, dynamic>?>(
      future: _request,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return const Center(child: Text('Could not load verification status.'));
        }
        final existing = snapshot.data;
        if (existing != null && ['pending', 'in_review'].contains(existing['status'])) {
          return ListView(padding: const EdgeInsets.all(20), children: [
            const Icon(Icons.hourglass_top_rounded, size: 44),
            const SizedBox(height: 12),
            const Text('Your request is being reviewed.',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text('Status: ${existing['status'].toString().replaceAll('_', ' ')}'),
            Text('Role: ${existing['contributor_role'].toString().replaceAll('_', ' ')}'),
            const SizedBox(height: 12),
            Text(existing['experience_summary']?.toString() ?? ''),
          ]);
        }
        if (existing != null && existing['status'] == 'verified') {
          return const Center(child: Padding(padding: EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.verified_rounded, size: 54),
              SizedBox(height: 12),
              Text('Contributor verified',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              Text('Your contributor status has been verified by an administrator.'),
            ])));
        }
        return ListView(padding: const EdgeInsets.all(20), children: [
          const Text('Help us verify cultural knowledge responsibly.',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('Verification helps editors understand a contributor’s experience. It does not automatically approve or publish submitted material.'),
          const SizedBox(height: 16),
          TextField(controller: _name, maxLength: 100,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Display name')),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: _role,
            decoration: const InputDecoration(labelText: 'Contributor role'),
            items: const [
              DropdownMenuItem(value: 'elder', child: Text('Elder')),
              DropdownMenuItem(value: 'native_speaker', child: Text('Native speaker')),
              DropdownMenuItem(value: 'cultural_leader', child: Text('Cultural leader')),
              DropdownMenuItem(value: 'historian', child: Text('Historian')),
              DropdownMenuItem(value: 'educator', child: Text('Educator')),
              DropdownMenuItem(value: 'institution', child: Text('Institution or organisation')),
            ],
            onChanged: _saving ? null : (value) =>
              setState(() => _role = value ?? _role),
          ),
          const SizedBox(height: 8),
          TextField(controller: _experience, minLines: 4, maxLines: 8,
            onChanged: (_) => setState(() {}),
            maxLength: 3000,
            decoration: const InputDecoration(
              labelText: 'Experience and knowledge',
              hintText: 'Describe your experience, community involvement or area of knowledge.')),
          const SizedBox(height: 8),
          TextField(controller: _references, minLines: 2, maxLines: 5,
            maxLength: 2000,
            decoration: const InputDecoration(
              labelText: 'Community references (optional)',
              hintText: 'Names or organisations that can confirm your work. Ask permission before sharing their details.')),
          const SizedBox(height: 12),
          const Text('Do not upload identity documents, private contact details or sensitive personal information. An administrator may contact you through the app once messaging is available.',
            style: TextStyle(fontSize: 12, height: 1.5)),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving || _name.text.trim().length < 2 ||
                _experience.text.trim().length < 30 ? null : _submit,
            child: Text(_saving ? 'Submitting…' : 'Submit verification request')),
        ]);
      },
    ),
  );
}

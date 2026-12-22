import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/adult_presence_service.dart';

class MemberProfilePage extends StatefulWidget {
  const MemberProfilePage({super.key, required this.user});

  final User user;

  @override
  State<MemberProfilePage> createState() => _MemberProfilePageState();
}

class _MemberProfilePageState extends State<MemberProfilePage> {
  final _username = TextEditingController();
  final _displayName = TextEditingController();
  final _bio = TextEditingController();
  final _location = TextEditingController();
  final _interests = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _profileExists = false;
  bool _discoverable = false;
  bool _showOnlineStatus = false;
  DateTime? _ageBandSetAt;
  String? _selectedAgeBand;
  String? _error;

  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _displayName.text =
        (widget.user.userMetadata?['display_name'] as String?)?.trim() ??
            widget.user.email?.split('@').first ??
            '';
    _loadProfile();
  }

  @override
  void dispose() {
    _username.dispose();
    _displayName.dispose();
    _bio.dispose();
    _location.dispose();
    _interests.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    try {
      final profile = await _client
          .from('member_profiles')
          .select(
            'username,display_name,bio,location_label,interests,'
            'is_discoverable,show_online_status,age_band_set_at',
          )
          .eq('user_id', widget.user.id)
          .maybeSingle();

      if (!mounted) return;
      if (profile != null) {
        _profileExists = true;
        _username.text = profile['username'] as String? ?? '';
        _displayName.text = profile['display_name'] as String? ?? '';
        _bio.text = profile['bio'] as String? ?? '';
        _location.text = profile['location_label'] as String? ?? '';
        final interests = profile['interests'];
        _interests.text = interests is List ? interests.join(', ') : '';
        _discoverable = profile['is_discoverable'] as bool? ?? false;
        _showOnlineStatus = profile['show_online_status'] as bool? ?? false;
        final setAt = profile['age_band_set_at'] as String?;
        _ageBandSetAt = setAt == null ? null : DateTime.tryParse(setAt);
      }
    } on PostgrestException catch (error) {
      _error = error.message;
    } catch (_) {
      _error = 'Could not load your community profile. Check your connection.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveProfile() async {
    final username = _username.text.trim().toLowerCase();
    final displayName = _displayName.text.trim();
    final ageBandRequired = _ageBandSetAt == null;

    if (!RegExp(r'^[a-z0-9_]{3,24}$').hasMatch(username)) {
      setState(() => _error =
          'Username must be 3–24 characters using lowercase letters, numbers or underscores.');
      return;
    }
    if (displayName.isEmpty || displayName.length > 40) {
      setState(() => _error = 'Enter a display name of up to 40 characters.');
      return;
    }
    if (ageBandRequired && _selectedAgeBand == null) {
      setState(() => _error = 'Choose your age group to finish profile setup.');
      return;
    }

    final interestList = _interests.text
        .split(',')
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .take(10)
        .toList();

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final profileData = <String, dynamic>{
        'username': username,
        'display_name': displayName,
        'bio': _bio.text.trim(),
        'location_label': _location.text.trim(),
        'interests': interestList,
        'is_discoverable': _discoverable,
        'show_online_status': _showOnlineStatus,
      };

      if (!_profileExists) {
        await _client.from('member_profiles').insert({
          ...profileData,
          'user_id': widget.user.id,
          'is_discoverable': false,
          'show_online_status': false,
        });
        _profileExists = true;
      }

      if (ageBandRequired && _selectedAgeBand != null) {
        await _client.from('member_profiles').update({
          'age_band': _selectedAgeBand,
          'is_discoverable': _discoverable,
          'show_online_status': _showOnlineStatus,
        }).eq('user_id', widget.user.id);
      } else {
        await _client
            .from('member_profiles')
            .update(profileData)
            .eq('user_id', widget.user.id);
      }

      final refreshed = await _client
          .from('member_profiles')
          .select(
            'username,display_name,bio,location_label,interests,'
            'is_discoverable,show_online_status,age_band_set_at',
          )
          .eq('user_id', widget.user.id)
          .single();

      if (!mounted) return;
      setState(() {
        _discoverable = refreshed['is_discoverable'] as bool? ?? false;
        _showOnlineStatus =
            refreshed['show_online_status'] as bool? ?? false;
        final setAt = refreshed['age_band_set_at'] as String?;
        _ageBandSetAt = setAt == null ? null : DateTime.tryParse(setAt);
      });

      await AdultPresenceService.instance.refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Community profile saved.')),
      );
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not save your profile. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ageBandLocked = _ageBandSetAt != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Community profile')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                const Text(
                  'Your Bakenye identity',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  'Choose what other members can see. Your email and account details stay private.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _username,
                  maxLength: 24,
                  autocorrect: false,
                  textCapitalization: TextCapitalization.none,
                  decoration: const InputDecoration(
                    labelText: 'Username',
                    prefixText: '@',
                    helperText: '3–24 lowercase letters, numbers or underscores.',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _displayName,
                  maxLength: 40,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Display name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _bio,
                  maxLength: 240,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Short biography',
                    hintText: 'Tell the community a little about yourself.',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _location,
                  maxLength: 80,
                  decoration: const InputDecoration(
                    labelText: 'Location (optional)',
                    hintText: 'Town, district or country — not your street address.',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _interests,
                  decoration: const InputDecoration(
                    labelText: 'Interests (optional)',
                    hintText: 'Language, music, history',
                    helperText: 'Separate interests with commas; up to 10.',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Safety and privacy',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                if (!ageBandLocked)
                  DropdownButtonFormField<String>(
                    value: _selectedAgeBand,
                    decoration: const InputDecoration(
                      labelText: 'Age group',
                      helperText:
                          'Used only to apply safer community visibility rules. This is self-declared.',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                          value: 'under_13', child: Text('Under 13')),
                      DropdownMenuItem(value: '13_15', child: Text('13–15')),
                      DropdownMenuItem(value: '16_17', child: Text('16–17')),
                      DropdownMenuItem(value: '18_plus', child: Text('18 or older')),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _selectedAgeBand = value),
                  )
                else
                  const ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.lock_outline_rounded),
                    title: Text('Age group saved'),
                    subtitle: Text(
                      'Your age group cannot be changed from the app.',
                    ),
                  ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _discoverable,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _discoverable = value),
                  title: const Text('Show my profile in Discover'),
                  subtitle: const Text(
                    'Youth profiles are visible only to other youth. Adult profiles are visible only to adults. Under-13 profiles are not discoverable.',
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _showOnlineStatus,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _showOnlineStatus = value),
                  title: const Text('Show when I am online'),
                  subtitle: const Text(
                    'Online visibility is disabled by the server for accounts under 18.',
                  ),
                ),
                const SizedBox(height: 12),
                if (_error != null) ...[
                  Text(
                    _error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                  const SizedBox(height: 12),
                ],
                FilledButton.icon(
                  onPressed: _saving ? null : _saveProfile,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(_saving ? 'Saving…' : 'Save profile'),
                ),
              ],
            ),
    );
  }
}

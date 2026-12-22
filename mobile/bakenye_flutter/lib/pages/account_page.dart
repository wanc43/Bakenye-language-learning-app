import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/learning_progress.dart';
import '../services/learning_repository.dart';
import 'admin_console_page.dart';
import 'member_profile_page.dart';
import 'age_assurance_page.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({super.key, required this.supabaseConfigured});

  final bool supabaseConfigured;

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _creatingAccount = false;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _authenticate() async {
    final email = _email.text.trim();
    final password = _password.text;
    if (email.isEmpty || !email.contains('@') || password.length < 8) {
      setState(() => _message =
          'Enter a valid email and a password of at least 8 characters.');
      return;
    }

    setState(() {
      _busy = true;
      _message = null;
    });

    try {
      final auth = Supabase.instance.client.auth;
      if (_creatingAccount) {
        final response = await auth.signUp(email: email, password: password);
        if (mounted) {
          setState(() => _message = response.session == null
              ? 'Account created. Check your email to confirm it, then sign in.'
              : 'Account created and signed in.');
        }
      } else {
        await auth.signInWithPassword(email: email, password: password);
        if (mounted) {
          setState(() => _message = 'Signed in. Your account is ready.');
        }
      }
    } on AuthException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _message =
            'Could not complete authentication. Check your connection and try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.auth.signOut();
      if (mounted) _showMessage('You have been signed out.');
    } on AuthException catch (error) {
      if (mounted) _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editDisplayName(User user) async {
    final controller = TextEditingController(
      text: (user.userMetadata?['display_name'] as String?) ?? '',
    );
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit display name'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 40,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Display name',
            hintText: 'How should we address you?',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (name == null || name.isEmpty || !mounted) return;
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(data: {'display_name': name}),
      );
      if (mounted) _showMessage('Display name updated.');
    } on AuthException catch (error) {
      if (mounted) _showMessage(error.message);
    } catch (_) {
      if (mounted) _showMessage('Could not update your display name.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendPasswordReset(User user) async {
    final email = user.email;
    if (email == null || email.isEmpty) return;
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(email);
      if (mounted) {
        _showMessage('Password reset instructions sent to $email.');
      }
    } on AuthException catch (error) {
      if (mounted) _showMessage(error.message);
    } catch (_) {
      if (mounted) _showMessage('Could not send password reset instructions.');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _showPrivacyInfo() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Privacy at Bakenye'),
        content: const Text(
          'Bakenye uses account details and learning activity to provide its '
          'services. Community features include member discovery, message '
          'requests, direct messages and moderated groups. Do not share '
          'passwords or sensitive personal information in community spaces.\n\n'
          'For accounts used by people aged 13–17, a parent or legal guardian '
          'must give consent before community features are enabled. The exact '
          'date of birth is checked by the server and is not retained. The '
          'guardian email and one-time consent token are erased after consent.\n\n'
          'IMPORTANT: This in-app summary is not a complete privacy notice. '
          'A full privacy notice, contact details and retention schedule must '
          'be published before production launch.',
          style: TextStyle(height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showAbout() {
    showAboutDialog(
      context: context,
      applicationName: 'Bakenye',
      applicationVersion: '0.1.0',
      applicationLegalese:
          'An independent project to preserve Lukenye language and Bakenye heritage.',
      children: const [
        SizedBox(height: 12),
        Text(
          'Bakenye brings together language learning, cultural heritage, '
          'community communication and trusted community news. Learning '
          'content and cultural records should be supplied or reviewed by '
          'knowledgeable community members before publication.',
          style: TextStyle(height: 1.5),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
      children: [
        const Text(
          'Profile',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.bold,
            color: Color(0xFF142B45),
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Your account, learning journey and app preferences.',
          style: TextStyle(color: Color(0xFF667085), height: 1.5),
        ),
        const SizedBox(height: 20),
        FutureBuilder<Set<String>>(
          future: LearningProgress.completedLessonIds(),
          builder: (context, snapshot) {
            final count = snapshot.data?.length ?? 0;
            return _ProfileLearningCard(
              completedCount: count,
              loading: snapshot.connectionState == ConnectionState.waiting,
            );
          },
        ),
        const SizedBox(height: 20),
        if (!widget.supabaseConfigured)
          const _BackendNotice()
        else
          StreamBuilder<AuthState>(
            stream: Supabase.instance.client.auth.onAuthStateChange,
            builder: (context, snapshot) {
              final user = Supabase.instance.client.auth.currentUser;
              if (user != null) return _signedInContent(user);
              return _guestContent();
            },
          ),
        const SizedBox(height: 22),
        const _ProfileSectionTitle(title: 'App settings'),
        const SizedBox(height: 8),
        _ProfileActionTile(
          icon: Icons.download_for_offline_outlined,
          title: 'Offline learning',
          subtitle: 'Offline lesson packs are being developed.',
          onTap: () => _showMessage(
            'Offline downloads will be available when lesson packs are released.',
          ),
        ),
        _ProfileActionTile(
          icon: Icons.notifications_none_rounded,
          title: 'Notifications',
          subtitle: 'Notification preferences will appear here when notifications launch.',
          onTap: () => _showMessage('Notifications are not available yet.'),
        ),
        const SizedBox(height: 18),
        const _ProfileSectionTitle(title: 'Privacy & support'),
        const SizedBox(height: 8),
        _ProfileActionTile(
          icon: Icons.shield_outlined,
          title: 'Privacy information',
          subtitle: 'What account information is used and why.',
          onTap: _showPrivacyInfo,
        ),
        _ProfileActionTile(
          icon: Icons.help_outline_rounded,
          title: 'Help & support',
          subtitle: 'Get help using Bakenye.',
          onTap: () => showDialog<void>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text('Help & support'),
              content: const Text(
                'For now, report app issues through the Bakenye project '
                'maintainers. In-app support contacts will be added when an '
                'official support channel is established.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Close'),
                ),
              ],
            ),
          ),
        ),
        _ProfileActionTile(
          icon: Icons.info_outline_rounded,
          title: 'About Bakenye',
          subtitle: 'Our purpose and project information.',
          onTap: _showAbout,
        ),
      ],
    );
  }

  Widget _signedInContent(User user) {
    final metadataName = user.userMetadata?['display_name'];
    final displayName = metadataName is String && metadataName.trim().isNotEmpty
        ? metadataName.trim()
        : 'Bakenye learner';
    final initials = displayName == 'Bakenye learner'
        ? 'B'
        : displayName.trim().split(RegExp(r'\s+')).take(2).map((part) =>
            part.isNotEmpty ? part[0].toUpperCase() : '').join();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE8EBF0)),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: const Color(0xFFEAF0F6),
                child: Text(
                  initials,
                  style: const TextStyle(
                    color: Color(0xFF142B45),
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(displayName,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 3),
                    Text(user.email ?? 'Email unavailable',
                        style: const TextStyle(
                            color: Color(0xFF667085), fontSize: 13)),
                    const SizedBox(height: 5),
                    const Text('Bakenye learner',
                        style: TextStyle(
                            color: Color(0xFF8A6A2E),
                            fontSize: 11,
                            fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Edit display name',
                onPressed: _busy ? null : () => _editDisplayName(user),
                icon: const Icon(Icons.edit_outlined),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: ListTile(
            leading: const Icon(Icons.verified_user_outlined),
            title: const Text('Age assurance & guardian consent'),
            subtitle: const Text('Complete your age check and, if aged 13–17, request parent or guardian consent.'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AgeAssurancePage(),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: ListTile(
            leading: const Icon(Icons.badge_outlined),
            title: const Text('Community profile'),
            subtitle: const Text('Set your username, biography and privacy controls.'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => MemberProfilePage(user: user),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        const _ProfileSectionTitle(title: 'My learning'),
        const SizedBox(height: 8),
        FutureBuilder<List<MobileLearningProgress>>(
          future: LearningRepository(Supabase.instance.client).getMyProgress(),
          builder: (context, progressSnapshot) {
            if (progressSnapshot.connectionState == ConnectionState.waiting) {
              return const Card(
                elevation: 0,
                child: ListTile(
                  leading: Icon(Icons.sync_rounded),
                  title: Text('Synced learning progress'),
                  subtitle: Text('Loading your progress…'),
                ),
              );
            }
            if (progressSnapshot.hasError) {
              return const _BackendNotice(
                message: 'Your account is active, but cloud learning progress '
                    'could not be loaded. Your device-local lesson record is '
                    'still shown above.',
              );
            }
            final progress =
                progressSnapshot.data ?? const <MobileLearningProgress>[];
            final completed =
                progress.where((item) => item.completedAt != null).length;
            final xp = progress.fold<int>(
                0, (total, item) => total + item.xpEarned);
            return Card(
              elevation: 0,
              child: ListTile(
                leading: const Icon(Icons.school_outlined,
                    color: Color(0xFF142B45)),
                title: const Text('Synced learning progress'),
                subtitle: Text('$completed lessons completed · $xp XP earned'),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        FutureBuilder<Map<String, dynamic>?>(
          future: Supabase.instance.client
              .from('profiles')
              .select('role,status')
              .eq('id', user.id)
              .maybeSingle(),
          builder: (context, snapshot) {
            final profile = snapshot.data;
            final isAdmin = profile != null &&
                ['admin', 'super_admin'].contains(profile['role']) &&
                profile['status'] == 'active';
            if (!isAdmin) return const SizedBox.shrink();
            return Card(
              child: ListTile(
                leading: const Icon(Icons.admin_panel_settings_rounded),
                title: const Text('Admin console'),
                subtitle: const Text('Publish updates and moderate community content.'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AdminConsolePage(),
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        const _ProfileSectionTitle(title: 'Account'),
        const SizedBox(height: 8),
        _ProfileActionTile(
          icon: Icons.lock_reset_outlined,
          title: 'Reset password',
          subtitle: 'Send password reset instructions to your email.',
          onTap: () => _sendPasswordReset(user),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _busy ? null : _signOut,
          icon: const Icon(Icons.logout_rounded),
          label: Text(_busy ? 'Please wait…' : 'Sign out'),
        ),
        if (_message != null) ...[
          const SizedBox(height: 8),
          Text(_message!, style: const TextStyle(height: 1.4)),
        ],
      ],
    );
  }

  Widget _guestContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFEAF0F6),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.person_outline_rounded, color: Color(0xFF142B45)),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'You are browsing as a guest. Lessons and public heritage '
                  'content can be explored without registering. Sign in to '
                  'sync your learning progress.',
                  style: TextStyle(color: Color(0xFF344054), height: 1.45),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          _creatingAccount ? 'Create your account' : 'Sign in',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: const InputDecoration(
            labelText: 'Email',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _password,
          obscureText: true,
          autofillHints: _creatingAccount
              ? const [AutofillHints.newPassword]
              : const [AutofillHints.password],
          decoration: const InputDecoration(
            labelText: 'Password (minimum 8 characters)',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _busy ? null : _authenticate,
          child: Text(_busy
              ? 'Please wait…'
              : _creatingAccount
                  ? 'Create account'
                  : 'Sign in'),
        ),
        TextButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                    _creatingAccount = !_creatingAccount;
                    _message = null;
                  }),
          child: Text(_creatingAccount
              ? 'Already have an account? Sign in'
              : 'New here? Create an account'),
        ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_message!, style: const TextStyle(height: 1.4)),
          ),
      ],
    );
  }
}

class _ProfileLearningCard extends StatelessWidget {
  const _ProfileLearningCard({
    required this.completedCount,
    required this.loading,
  });

  final int completedCount;
  final bool loading;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: const Color(0xFF142B45),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            const Icon(Icons.auto_stories_rounded,
                color: Color(0xFFD6A84F), size: 30),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('My learning journey',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16)),
                  const SizedBox(height: 4),
                  Text(
                    loading
                        ? 'Loading lesson activity…'
                        : '$completedCount lessons completed on this device',
                    style: const TextStyle(
                        color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}

class _ProfileSectionTitle extends StatelessWidget {
  const _ProfileSectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Text(
        title,
        style: const TextStyle(
          color: Color(0xFF142B45),
          fontSize: 17,
          fontWeight: FontWeight.bold,
        ),
      );
}

class _ProfileActionTile extends StatelessWidget {
  const _ProfileActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          leading: Icon(icon, color: const Color(0xFF142B45)),
          title: Text(title,
              style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      );
}

class _BackendNotice extends StatelessWidget {
  const _BackendNotice({
    this.message =
        'Guest browsing is available. Account sign-in is disabled until the app receives Bakenye Supabase public credentials.',
  });

  final String message;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF7E8),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFF1E2C4)),
        ),
        child: Text(
          message,
          style: const TextStyle(color: Color(0xFF604B2B), height: 1.5),
        ),
      );
}

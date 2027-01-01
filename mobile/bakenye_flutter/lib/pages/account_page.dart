import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/learning_progress.dart';
import '../services/learning_repository.dart';
import 'admin_dashboard_page.dart';
import 'admin_console_page.dart';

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
  bool _passwordVisible = false;
  bool _busy = false;
  String? _message;
  late Future<_LearningStats> _learningStats;

  @override
  void initState() {
    super.initState();
    if (widget.supabaseConfigured) _learningStats = _loadLearningStats();
  }

  @override
  void didUpdateWidget(covariant AccountPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.supabaseConfigured && widget.supabaseConfigured) {
      _learningStats = _loadLearningStats();
    }
  }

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
      setState(() => _message = 'Enter a valid email and a password of at least 8 characters.');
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
        if (mounted) setState(() => _message = 'Signed in. Your account is ready.');
      }
    } on AuthException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted) setState(() => _message = 'Could not complete authentication. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<_LearningStats> _loadLearningStats() async {
    final repository = LearningRepository(Supabase.instance.client);
    final courses = await repository.getPublishedCourses();
    final lessonGroups = await Future.wait(
      courses.map((course) => repository.getPublishedLessons(course.id)),
    );
    final lessons = lessonGroups.expand((group) => group).toList(growable: false);
    final exerciseGroups = await Future.wait(
      lessons.map((lesson) => repository.getPublishedExercises(lesson.id)),
    );
    return _LearningStats(
      courses: courses.length,
      lessons: lessons.length,
      exercises: exerciseGroups.fold<int>(0, (total, group) => total + group.length),
    );
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.auth.signOut();
      if (mounted) setState(() => _message = 'Signed out.');
    } on AuthException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
      children: [
        Text('Your account',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.onSurface)),
        const SizedBox(height: 8),
        Text('Browse and learn as a guest. An account will let you sync progress across devices.',
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.5)),
        const SizedBox(height: 16),
        if (widget.supabaseConfigured)
          FutureBuilder<_LearningStats>(
            future: _learningStats,
            builder: (context, snapshot) {
              final stats = snapshot.data;
              return Card(
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Published learning catalogue',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      Text(
                        snapshot.connectionState == ConnectionState.waiting
                            ? 'Loading published lessons…'
                            : snapshot.hasError
                                ? 'Learning catalogue is temporarily unavailable.'
                                : 'Live content available to learners.',
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12),
                      ),
                      if (stats != null) ...[
                        const SizedBox(height: 14),
                        Row(children: [
                          Expanded(child: _CatalogueStat(value: '${stats.courses}', label: 'Courses')),
                          Expanded(child: _CatalogueStat(value: '${stats.lessons}', label: 'Lessons')),
                          Expanded(child: _CatalogueStat(value: '${stats.exercises}', label: 'Practice checks')),
                        ]),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        const SizedBox(height: 16),
        FutureBuilder<Set<String>>(
          future: LearningProgress.completedLessonIds(),
          builder: (context, snapshot) {
            final count = snapshot.data?.length ?? 0;
            return Card(
              elevation: 0,
              child: ListTile(
                leading: Icon(Icons.auto_awesome_rounded, color: Theme.of(context).colorScheme.onSurface),
                title: const Text('Lessons completed'),
                subtitle: Text(snapshot.connectionState == ConnectionState.waiting
                    ? 'Loading local progress…'
                    : '$count completed on this device'),
              ),
            );
          },
        ),
        const SizedBox(height: 18),
        if (!widget.supabaseConfigured)
          const _BackendNotice()
        else
          StreamBuilder<AuthState>(
            stream: Supabase.instance.client.auth.onAuthStateChange,
            builder: (context, snapshot) {
              final user = Supabase.instance.client.auth.currentUser;
              if (user != null) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Signed in as ${user.email ?? 'Bakenye learner'}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    FutureBuilder<Map<String, dynamic>?>(
                      future: Supabase.instance.client
                          .from('profiles')
                          .select('role, status')
                          .eq('id', user.id)
                          .maybeSingle(),
                      builder: (context, roleSnapshot) {
                        final profile = roleSnapshot.data;
                        final role = profile?['role'] as String?;
                        final active = profile?['status'] == 'active';
                        if (!active || !{'admin', 'super_admin', 'historian'}.contains(role)) {
                          return const SizedBox.shrink();
                        }
                        return Column(
                          children: [
                            if ({'admin', 'super_admin'}.contains(role))
                              Card(
                                elevation: 0,
                                child: ListTile(
                                  leading: const Icon(Icons.admin_panel_settings_outlined),
                                  title: const Text('Community & archive moderation'),
                                  subtitle: Text('Signed in with ' + role! + ' access'),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => const AdminConsolePage(),
                                    ),
                                  ),
                                ),
                              ),
                            Card(
                              elevation: 0,
                              child: ListTile(
                                leading: const Icon(Icons.school_outlined),
                                title: const Text('Learning administration'),
                                subtitle: Text('Signed in with ' + role! + ' access'),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const AdminDashboardPage(),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    FutureBuilder<List<MobileLearningProgress>>(
                      future: LearningRepository(Supabase.instance.client).getMyProgress(),
                      builder: (context, progressSnapshot) {
                        if (progressSnapshot.connectionState == ConnectionState.waiting) {
                          return const ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text('Cloud progress'),
                            subtitle: Text('Loading your synced progress…'),
                          );
                        }
                        if (progressSnapshot.hasError) {
                          return const _BackendNotice(
                            message: 'You are signed in, but cloud progress is unavailable. The learning database may not yet be deployed to this Supabase project.',
                          );
                        }
                        final progress = progressSnapshot.data ?? const <MobileLearningProgress>[];
                        final completed = progress.where((item) => item.completedAt != null).length;
                        final xp = progress.fold<int>(0, (total, item) => total + item.xpEarned);
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Synced learning progress'),
                          subtitle: Text('$completed lessons completed · $xp XP earned'),
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: _busy ? null : _signOut,
                      child: Text(_busy ? 'Please wait…' : 'Sign out'),
                    ),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(_creatingAccount ? 'Create your account' : 'Sign in',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _password,
                    obscureText: !_passwordVisible,
                    autofillHints: _creatingAccount
                        ? const [AutofillHints.newPassword]
                        : const [AutofillHints.password],
                    decoration: InputDecoration(
                      labelText: 'Password (minimum 8 characters)',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: _passwordVisible ? 'Hide password' : 'Show password',
                        onPressed: () => setState(() {
                          _passwordVisible = !_passwordVisible;
                        }),
                        icon: Icon(
                          _passwordVisible ? Icons.visibility_off : Icons.visibility,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: _busy ? null : _authenticate,
                    child: Text(_busy ? 'Please wait…' : _creatingAccount ? 'Create account' : 'Sign in'),
                  ),
                  TextButton(
                    onPressed: _busy ? null : () => setState(() {
                      _creatingAccount = !_creatingAccount;
                      _message = null;
                    }),
                    child: Text(_creatingAccount ? 'Already have an account? Sign in' : 'New here? Create an account'),
                  ),
                  if (_message != null) Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_message!, style: const TextStyle(height: 1.4)),
                  ),
                ],
              );
            },
          ),
      ],
    );
  }
}

class _LearningStats {
  const _LearningStats({
    required this.courses,
    required this.lessons,
    required this.exercises,
  });

  final int courses;
  final int lessons;
  final int exercises;
}

class _BackendNotice extends StatelessWidget {
  const _BackendNotice({this.message = 'Guest browsing is available. Account sign-in is disabled until the app receives Bakenye Supabase public credentials. The local progress store is prepared; lesson-level tracking is not active in this preview.'});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.secondaryContainer,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: Text(
      message,
      style: TextStyle(color: Theme.of(context).colorScheme.onSecondaryContainer, height: 1.5),
    ),
  );
}


class _CatalogueStat extends StatelessWidget {
  const _CatalogueStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Text(value,
              style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface)),
          Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ],
      );
}

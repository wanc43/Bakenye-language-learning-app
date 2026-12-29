import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pages/account_page.dart';
import 'pages/demo_learning_page.dart';
import 'services/demo_content.dart';
import 'pages/published_learning_page.dart';
import 'pages/community_page.dart';
import 'pages/explore_page.dart';
import 'pages/news_page.dart';
import 'pages/videos_page.dart';
import 'pages/lukenye_music_page.dart';
import 'pages/documents_page.dart';
import 'pages/notifications_page.dart';
import 'services/content_category_style.dart';

const _supabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://mmkucjtoulveeowyiccv.supabase.co',
);
const _supabasePublishableKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
  defaultValue: 'sb_publishable_1m88DEZoueNHd8uxdWBIkQ_94mJU8uN',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (_supabaseUrl.isNotEmpty && _supabasePublishableKey.isNotEmpty) {
    await Supabase.initialize(
      url: _supabaseUrl,
      publishableKey: _supabasePublishableKey,
    );
  }

  runApp(BakenyeApp(
    supabaseConfigured: _supabaseUrl.isNotEmpty &&
        _supabasePublishableKey.isNotEmpty,
  ));
}

class BakenyeScrollBehavior extends MaterialScrollBehavior {
  const BakenyeScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    final platform = Theme.of(context).platform;
    if (platform == TargetPlatform.android || platform == TargetPlatform.iOS) {
      return const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
    }
    return const ClampingScrollPhysics();
  }
}

class BakenyeApp extends StatefulWidget {
  const BakenyeApp({super.key, this.supabaseConfigured = false});

  final bool supabaseConfigured;

  @override
  State<BakenyeApp> createState() => _BakenyeAppState();
}

class _BakenyeAppState extends State<BakenyeApp> with WidgetsBindingObserver {
  Timer? _presenceTimer;
  StreamSubscription<AuthState>? _authSubscription;
  static const _themePreferenceKey = 'bakenye_theme_mode';
  ThemeMode _themeMode = ThemeMode.light;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restoreThemePreference();
    if (widget.supabaseConfigured) {
      final client = Supabase.instance.client;
      _authSubscription = client.auth.onAuthStateChange.listen((state) {
        if (state.session != null) {
          _startPresence();
        } else {
          _stopPresence();
        }
      });
      if (client.auth.currentUser != null) _startPresence();
    }
  }

  @override
  void dispose() {
    _stopPresence();
    _authSubscription?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.supabaseConfigured &&
        Supabase.instance.client.auth.currentUser != null) {
      _startPresence();
    } else {
      _stopPresence();
    }
  }

  void _startPresence() {
    _presenceTimer?.cancel();
    _markOnline();
    _presenceTimer = Timer.periodic(const Duration(minutes: 1), (_) => _markOnline());
  }

  void _stopPresence() {
    _presenceTimer?.cancel();
    _presenceTimer = null;
  }

  Future<void> _markOnline() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      await Supabase.instance.client.from('member_presence').upsert({
        'user_id': user.id,
        'last_seen_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'user_id');
    } catch (_) {
      // Presence is best-effort and must never interrupt the rest of the app.
    }
  }

  Future<void> _restoreThemePreference() async {
    final preferences = await SharedPreferences.getInstance();
    final savedMode = preferences.getString(_themePreferenceKey);
    if (!mounted) return;
    setState(() {
      _themeMode = savedMode == 'dark' ? ThemeMode.dark : ThemeMode.light;
    });
  }

  Future<void> _toggleTheme() async {
    final nextMode =
        _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    setState(() => _themeMode = nextMode);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _themePreferenceKey,
      nextMode == ThemeMode.dark ? 'dark' : 'light',
    );
  }

  ThemeData _buildTheme(Brightness brightness) {
    const navy = Color(0xFF142B45);
    const gold = Color(0xFFD6A84F);
    final isDark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: navy,
      brightness: brightness,
      primary: isDark ? const Color(0xFFE5B95F) : navy,
      secondary: gold,
      surface: isDark ? const Color(0xFF171F2B) : const Color(0xFFF7F8FA),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor:
          isDark ? const Color(0xFF101722) : const Color(0xFFF7F8FA),
      canvasColor: isDark ? const Color(0xFF171F2B) : Colors.white,
      cardColor: isDark ? const Color(0xFF1B2634) : Colors.white,
      appBarTheme: AppBarTheme(
        backgroundColor:
            isDark ? const Color(0xFF101722) : const Color(0xFFF7F8FA),
        foregroundColor: isDark ? Colors.white : navy,
        elevation: 0,
        centerTitle: false,
      ),
      dividerTheme: DividerThemeData(
        color: isDark ? const Color(0xFF344253) : const Color(0xFFE5E9EF),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isDark ? const Color(0xFF171F2B) : Colors.white,
        indicatorColor: isDark
            ? const Color(0xFF39485B)
            : const Color(0xFFE8EDF4),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: isDark ? const Color(0xFF101722) : null,
        indicatorColor: isDark
            ? const Color(0xFF39485B)
            : const Color(0xFFE8EDF4),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: isDark ? const Color(0xFF1B2634) : Colors.white,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Bakenye',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const BakenyeScrollBehavior(),
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      themeMode: _themeMode,
      home: BakenyeShell(
        supabaseConfigured: widget.supabaseConfigured,
        themeMode: _themeMode,
        onToggleTheme: _toggleTheme,
      ),
    );
  }
}

class BakenyeShell extends StatefulWidget {
  const BakenyeShell({
    super.key,
    this.supabaseConfigured = false,
    required this.themeMode,
    required this.onToggleTheme,
  });

  final bool supabaseConfigured;
  final ThemeMode themeMode;
  final VoidCallback onToggleTheme;

  @override
  State<BakenyeShell> createState() => _BakenyeShellState();
}

class _BakenyeShellState extends State<BakenyeShell> {
  int _selectedIndex = 0;
  final Set<int> _visitedIndices = {0};

  static const _mobileTabs = [0, 1, 2, 4, 8];

  void _selectTab(int index) => setState(() {
    _selectedIndex = index;
    _visitedIndices.add(index);
  });

  List<Widget> _pages() => [
    if (_visitedIndices.contains(0)) HomePage(onOpenLearn: () => _selectTab(1)) else const SizedBox.shrink(),
    if (_visitedIndices.contains(1)) LearningPage(supabaseConfigured: widget.supabaseConfigured) else const SizedBox.shrink(),
    if (_visitedIndices.contains(2)) ExplorePage(
      supabaseConfigured: widget.supabaseConfigured,
      onOpenMusic: () => _selectTab(6),
    ) else const SizedBox.shrink(),
    if (_visitedIndices.contains(3)) VideosPage(
      supabaseConfigured: widget.supabaseConfigured,
      isActive: _selectedIndex == 3,
    ) else const SizedBox.shrink(),
    if (_visitedIndices.contains(4)) CommunityPage(
      supabaseConfigured: widget.supabaseConfigured,
      onOpenMusic: () => _selectTab(6),
      onOpenVideos: () => _selectTab(3),
      onOpenLibrary: () => _selectTab(7),
      onOpenNews: () => _selectTab(5),
      onOpenSection: _selectTab,
    ) else const SizedBox.shrink(),
    if (_visitedIndices.contains(5)) NewsPage(supabaseConfigured: widget.supabaseConfigured) else const SizedBox.shrink(),
    if (_visitedIndices.contains(6)) LukenyeMusicPage(supabaseConfigured: widget.supabaseConfigured) else const SizedBox.shrink(),
    if (_visitedIndices.contains(7)) DocumentsPage(supabaseConfigured: widget.supabaseConfigured) else const SizedBox.shrink(),
    if (_visitedIndices.contains(8)) ProfilePage(supabaseConfigured: widget.supabaseConfigured) else const SizedBox.shrink(),
  ];

  NavigationDestination _destination(
    BuildContext context,
    IconData icon,
    IconData selectedIcon,
    String label, {
    BakenyeContentCategory? category,
  }) {
    final brightness = Theme.of(context).brightness;
    final color = category == null
        ? Theme.of(context).colorScheme.secondary
        : BakenyeCategoryStyle.forCategory(category).foreground(brightness);
    return NavigationDestination(
      icon: Icon(icon, color: color),
      selectedIcon: Icon(selectedIcon, color: color),
      label: label,
    );
  }

  List<NavigationDestination> _destinations(BuildContext context) => [
    _destination(context, Icons.home_outlined, Icons.home_rounded, 'Home'),
    _destination(context, Icons.school_outlined, Icons.school_rounded, 'Learn', category: BakenyeContentCategory.learn),
    _destination(context, Icons.explore_outlined, Icons.explore_rounded, 'Explore', category: BakenyeContentCategory.explore),
    _destination(context, Icons.video_library_outlined, Icons.video_library_rounded, 'Videos', category: BakenyeContentCategory.videos),
    _destination(context, Icons.groups_outlined, Icons.groups_rounded, 'Community', category: BakenyeContentCategory.community),
    _destination(context, Icons.newspaper_outlined, Icons.newspaper_rounded, 'News', category: BakenyeContentCategory.news),
    _destination(context, Icons.library_music_outlined, Icons.library_music_rounded, 'Music', category: BakenyeContentCategory.music),
    _destination(context, Icons.folder_copy_outlined, Icons.folder_copy_rounded, 'Archive', category: BakenyeContentCategory.archive),
    _destination(context, Icons.person_outline_rounded, Icons.person_rounded, 'Profile'),
  ];

  @override
  Widget build(BuildContext context) {
    final pages = _pages();
    return Scaffold(
      appBar: AppBar(
        title: const Text('BAKENYE', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2)),
        actions: [
          IconButton(
            tooltip: widget.themeMode == ThemeMode.dark
                ? 'Switch to light theme'
                : 'Switch to dark theme',
            onPressed: widget.onToggleTheme,
            icon: Icon(
              widget.themeMode == ThemeMode.dark
                  ? Icons.light_mode_rounded
                  : Icons.dark_mode_rounded,
            ),
          ),
          _NotificationAction(supabaseConfigured: widget.supabaseConfigured, onOpenSection: _selectTab),
          if (MediaQuery.sizeOf(context).width < 900)
            PopupMenuButton<int>(
              tooltip: 'More sections',
              onSelected: _selectTab,
              itemBuilder: (context) => const [
                PopupMenuItem(value: 3, child: ListTile(leading: Icon(Icons.video_library_outlined), title: Text('Videos'))),
                PopupMenuItem(value: 5, child: ListTile(leading: Icon(Icons.newspaper_outlined), title: Text('News'))),
                PopupMenuItem(value: 6, child: ListTile(leading: Icon(Icons.library_music_outlined), title: Text('Lukenye Music'))),
                PopupMenuItem(value: 7, child: ListTile(leading: Icon(Icons.folder_copy_outlined), title: Text('Community Archive'))),
              ],
            ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final content = IndexedStack(index: _selectedIndex, children: pages);
          if (constraints.maxWidth < 900) return content;
          return Row(
            children: [
              NavigationRail(
                selectedIndex: _selectedIndex,
                onDestinationSelected: _selectTab,
                labelType: NavigationRailLabelType.all,
                destinations: _destinations(context).map((destination) => NavigationRailDestination(
                  icon: destination.icon,
                  selectedIcon: destination.selectedIcon,
                  label: Text(destination.label),
                )).toList(),
              ),
              const VerticalDivider(width: 1),
              Expanded(child: content),
            ],
          );
        },
      ),
      bottomNavigationBar: MediaQuery.sizeOf(context).width >= 900
          ? null
          : NavigationBar(
              selectedIndex: (_mobileTabs.contains(_selectedIndex) ? _mobileTabs.indexOf(_selectedIndex) : 3),
              onDestinationSelected: (index) => _selectTab(_mobileTabs[index]),
              destinations: [
                _destination(context, Icons.home_outlined, Icons.home_rounded, 'Home'),
                _destination(context, Icons.school_outlined, Icons.school_rounded, 'Learn', category: BakenyeContentCategory.learn),
                _destination(context, Icons.explore_outlined, Icons.explore_rounded, 'Explore', category: BakenyeContentCategory.explore),
                _destination(context, Icons.groups_outlined, Icons.groups_rounded, 'Community', category: BakenyeContentCategory.community),
                _destination(context, Icons.person_outline_rounded, Icons.person_rounded, 'Profile'),
              ],
            ),
    );
  }
}

class _NotificationAction extends StatefulWidget {
  const _NotificationAction({required this.supabaseConfigured, required this.onOpenSection});

  final bool supabaseConfigured;
  final ValueChanged<int> onOpenSection;

  @override
  State<_NotificationAction> createState() => _NotificationActionState();
}

class _NotificationActionState extends State<_NotificationAction> {
  String? _streamUserId;
  Stream<List<Map<String, dynamic>>>? _stream;

  @override
  Widget build(BuildContext context) {
    final supabaseConfigured = widget.supabaseConfigured;
    final onOpenSection = widget.onOpenSection;
    final user = supabaseConfigured ? Supabase.instance.client.auth.currentUser : null;
    if (user == null) {
      return IconButton(
        tooltip: 'Notifications',
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => NotificationsPage(supabaseConfigured: supabaseConfigured, onOpenSection: onOpenSection),
        )),
        icon: const Icon(Icons.notifications_none_rounded),
      );
    }

    if (_streamUserId != user.id) {
      _streamUserId = user.id;
      _stream = Supabase.instance.client
          .from('app_notifications')
          .stream(primaryKey: ['id'])
          .eq('user_id', user.id);
    }
    final stream = _stream;
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snapshot) {
        final unread = (snapshot.data ?? const [])
            .where((item) => item['is_read'] != true).length;
        return IconButton(
          tooltip: unread == 0 ? 'Notifications' : '$unread unread notifications',
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => NotificationsPage(supabaseConfigured: supabaseConfigured, onOpenSection: onOpenSection),
          )),
          icon: Badge(
            isLabelVisible: unread > 0,
            label: Text(unread > 99 ? '99+' : '$unread'),
            child: const Icon(Icons.notifications_none_rounded),
          ),
        );
      },
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.onOpenLearn});

  final VoidCallback onOpenLearn;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: const Color(0xFF142B45),
            borderRadius: BorderRadius.circular(24),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('OUR LANGUAGE. OUR HERITAGE.',
                  style: TextStyle(
                    color: Color(0xFFD6A84F),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.4,
                  )),
              SizedBox(height: 14),
              Text(
                'Keep the Bakenye story alive.',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 27,
                  height: 1.15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 10),
              Text(
                'Learn, connect and preserve our heritage.',
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
            ],
          ),
        ),
        const SizedBox(height: 26),
        const _SectionHeading(title: 'Your learning journey'),
        const SizedBox(height: 12),
        const _FeatureCard(
          icon: Icons.menu_book_rounded,
          title: 'Learn Lukenye',
          subtitle: 'Beginner lessons with clearly labelled Luganda bridge references while Lukenye forms await speaker verification.',
          tag: 'LEARN',
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: onOpenLearn,
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Open Learn Lukenye'),
        ),
        const SizedBox(height: 12),
        const _FeatureCard(
          icon: Icons.auto_stories_rounded,
          title: 'Bakenye heritage',
          subtitle: 'Explore history, traditions and community stories.',
          tag: 'EXPLORE',
        ),
        const SizedBox(height: 24),
        const _SectionHeading(title: 'A living archive'),
        const SizedBox(height: 8),
        const Text(
          'Official learning materials and cultural records will be '
          'published by approved Bakenye administrators.',
          style: TextStyle(height: 1.5),
        ),
      ],
    );
  }
}

class LearningPage extends StatelessWidget {
  const LearningPage({super.key, required this.supabaseConfigured});

  final bool supabaseConfigured;

  @override
  Widget build(BuildContext context) {
    if (supabaseConfigured) {
      return const PublishedLearningPage();
    }
    return const _PreviewLearningPage();
  }
}

class _PreviewLearningPage extends StatelessWidget {
  const _PreviewLearningPage();

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          const _SectionHeading(title: 'Learn Lukenye'),
          const SizedBox(height: 6),
          const Text('Choose a course and learn at your own pace.',
              style: TextStyle()),
          const SizedBox(height: 16),
          _CourseCard(
            title: 'Lukenye foundations',
            subtitle: 'A guided starting point for new learners.',
            lessons: '2 lessons · Beginner',
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const CoursePage(),
            )),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const DemoLearningPage(),
            )),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Open interactive demo courses'),
          ),
          const SizedBox(height: 12),
          const _InfoNote(
            text: 'DEMO CONTENT · These English sample lessons demonstrate the learning experience. They are not published Lukenye lessons. Demo answers stay on this device and do not award XP.',
          ),
        ],
      );
}

class CoursePage extends StatelessWidget {
  const CoursePage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Lukenye foundations')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF142B45),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('BEGINNER', style: TextStyle(
                      color: Color(0xFFD6A84F), fontWeight: FontWeight.bold)),
                  SizedBox(height: 10),
                  Text('Lukenye foundations', style: TextStyle(
                      color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                  SizedBox(height: 8),
                  Text('A guided course for your Lukenye learning journey.',
                      style: TextStyle(color: Colors.white70)),
                ],
              ),
            ),
            const SizedBox(height: 22),
            const _SectionHeading(title: 'UNIT 1 · GETTING STARTED'),
            const SizedBox(height: 10),
            _LessonTile(
              title: 'Welcome to Bakenye',
              subtitle: '2 min · How lessons are prepared',
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const LessonPage(),
              )),
            ),
            const SizedBox(height: 18),
            const _SectionHeading(title: 'UNIT 2 · LANGUAGE LESSONS'),
            const SizedBox(height: 10),
            const _LessonTile(
              title: 'First Lukenye words',
              subtitle: 'Coming soon · Verified content pending',
              enabled: false,
            ),
          ],
        ),
      );
}

class LessonPage extends StatefulWidget {
  const LessonPage({super.key});

  @override
  State<LessonPage> createState() => _LessonPageState();
}

class _LessonPageState extends State<LessonPage> {
  int? selected;
  bool submitted = false;
  Future<void> _submitAnswer() async {
    setState(() => submitted = true);
  }
  final options = const [
    'The app guesses the words',
    'Knowledgeable speakers supply and review it',
    'It is copied from an unrelated language',
    'It is published without review',
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Lesson')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const _InfoNote(
              text: 'PRODUCT PREVIEW · This is demonstration content, not an '
                  'official Lukenye language lesson.',
            ),
            const SizedBox(height: 16),
            Text('Welcome to Bakenye',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface)),
            const SizedBox(height: 12),
            const Text(
              'Bakenye is being built to preserve and teach Lukenye. Language '
              'lessons will use words, meanings, examples and pronunciation '
              'supplied by knowledgeable Bakenye speakers and reviewed before '
              'publication.\n\nThis preview explains the content standard; it '
              'does not teach Lukenye vocabulary. Authentic language material '
              'will replace preview content after verification.',
              style: TextStyle(fontSize: 16, height: 1.6),
            ),
            const SizedBox(height: 24),
            const _SectionHeading(title: 'Quick check'),
            const SizedBox(height: 8),
            const Text(
              'What must happen before Lukenye teaching material is published?',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < options.length; i++)
              Card(
                elevation: 0,
                child: RadioListTile<int>(
                  value: i,
                  groupValue: selected,
                  onChanged: submitted ? null : (value) =>
                      setState(() => selected = value),
                  title: Text(options[i]),
                ),
              ),
            if (submitted)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  selected == 1
                      ? 'Correct. Only authentic, reviewed language material will be published.'
                      : 'Not quite. Bakenye will only publish authentic material supplied and reviewed by knowledgeable speakers.',
                  style: const TextStyle(height: 1.5),
                ),
              ),
            FilledButton(
              onPressed: selected == null || submitted
                  ? null
                  : _submitAnswer,
              child: Text(submitted ? 'Answer checked' : 'Check answer'),
            ),
          ],
        ),
      );
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({
    required this.title,
    required this.subtitle,
    required this.lessons,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String lessons;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        color: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Theme.of(context).dividerColor),
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.all(16),
          leading: const CircleAvatar(
            child: Icon(Icons.translate_rounded, color: Color(0xFF142B45)),
          ),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text('$subtitle\n$lessons'),
          ),
          isThreeLine: true,
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      );
}

class _LessonTile extends StatelessWidget {
  const _LessonTile({
    required this.title,
    required this.subtitle,
    this.enabled = true,
    this.onTap,
  });

  final String title;
  final String subtitle;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        child: ListTile(
          leading: Icon(
            enabled ? Icons.play_circle_outline_rounded : Icons.lock_clock_outlined,
            color: Theme.of(context).colorScheme.primary,
          ),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: enabled ? onTap : null,
        ),
      );
}

class _InfoNote extends StatelessWidget {
  const _InfoNote({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.secondaryContainer,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Text(text,
            style: TextStyle(color: Theme.of(context).colorScheme.onSecondaryContainer, height: 1.45)),
      );
}

class HeritagePage extends StatelessWidget {
  const HeritagePage({super.key});

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: const Color(0xFF142B45),
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'IDENTITY · MEMORY · COMMUNITY',
                  style: TextStyle(
                    color: Color(0xFFD6A84F),
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
                SizedBox(height: 12),
                Text(
                  'Our heritage, carefully preserved.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 25,
                    height: 1.15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 10),
                Text(
                  'A home for Bakenye history, traditions, voices and '
                  'knowledge—shared with care and reviewed before publication.',
                  style: TextStyle(color: Colors.white70, height: 1.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const _SectionHeading(title: 'Explore the archive'),
          const SizedBox(height: 6),
          const Text(
            'Choose a collection. Verified contributions will be added '
            'as they are reviewed by the community and authorized editors.',
            style: TextStyle(height: 1.5),
          ),
          const SizedBox(height: 14),
          const _SectionHeading(title: 'Sample archive entries'),
          const SizedBox(height: 8),
          const _InfoNote(
            text: 'DEMO ARCHIVE · The entries below are templates showing how sourced material will be displayed. They are not Bakenye historical or cultural claims.',
          ),
          const SizedBox(height: 8),
          for (final record in demoArchiveRecords)
            Card(
              elevation: 0,
              child: ListTile(
                leading: Icon(Icons.article_outlined, color: Theme.of(context).colorScheme.primary),
                title: Text(record.title),
                subtitle: Text('${record.category} · ${record.description}'),
                isThreeLine: true,
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: Text(record.title),
                    content: Text(record.note),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        child: const Text('Close'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 14),
          _HeritageCollectionCard(
            icon: Icons.history_edu_rounded,
            title: 'History & origins',
            subtitle: 'Historical records and documented accounts.',
          ),
          const SizedBox(height: 10),
          _HeritageCollectionCard(
            icon: Icons.diversity_3_rounded,
            title: 'Traditions & practices',
            subtitle: 'Cultural practices shared with context and consent.',
          ),
          const SizedBox(height: 10),
          _HeritageCollectionCard(
            icon: Icons.forum_outlined,
            title: 'Community stories',
            subtitle: 'First-hand memories and approved community voices.',
          ),
          const SizedBox(height: 10),
          _HeritageCollectionCard(
            icon: Icons.record_voice_over_rounded,
            title: 'Lukenye language archive',
            subtitle: 'Words, meanings and recordings reviewed by speakers.',
          ),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.verified_user_outlined,
                    color: Theme.of(context).colorScheme.onSecondaryContainer),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Respect comes first. Cultural and language material '
                    'will only be published with appropriate sources, '
                    'community review and permission.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSecondaryContainer,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
}

class _HeritageCollectionCard extends StatelessWidget {
  const _HeritageCollectionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        color: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(17),
          side: BorderSide(color: Theme.of(context).dividerColor),
        ),
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: Theme.of(context).colorScheme.primary),
          ),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(subtitle),
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => showDialog<void>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: Text(title),
              content: const Text(
                'This collection is being prepared. Only sourced, '
                'reviewed and approved material will appear here.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Close'),
                ),
              ],
            ),
          ),
        ),
      );
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key, required this.supabaseConfigured});

  final bool supabaseConfigured;

  @override
  Widget build(BuildContext context) => AccountPage(
        supabaseConfigured: supabaseConfigured,
      );
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Text(
        title,
        style: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.bold,
          color: Theme.of(context).colorScheme.primary,
        ),
      );
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.tag,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String tag;

  @override
  Widget build(BuildContext context) {
    final category = tag.toLowerCase() == 'learn'
        ? BakenyeContentCategory.learn
        : BakenyeContentCategory.explore;
    final style = BakenyeCategoryStyle.forCategory(category);
    final accent = style.foreground(Theme.of(context).brightness);
    return Card(
      elevation: 0,
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(17),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: style.surface(Theme.of(context).brightness),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: accent),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(subtitle,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(tag,
                style: TextStyle(
                  color: accent,
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  letterSpacing: .5,
                )),
          ],
        ),
      ),
    );
  }
}


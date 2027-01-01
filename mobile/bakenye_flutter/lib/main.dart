import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pages/account_page.dart';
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
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Published Lukenye lessons are unavailable until the Bakenye service is connected.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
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


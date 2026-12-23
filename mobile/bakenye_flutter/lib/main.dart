import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'pages/account_page.dart';
import 'pages/published_learning_page.dart';
import 'pages/explore_page.dart';
import 'pages/community_page.dart';
import 'pages/news_page.dart';
import 'pages/videos_page.dart';
import 'pages/lukenye_music_page.dart';
import 'pages/vocabulary_page.dart';
import 'services/sound_preferences.dart';
import 'services/learning_sync_service.dart';
import 'services/theme_preferences.dart';

const _supabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://mmkucjtoulveeowyiccv.supabase.co',
);
const _supabasePublishableKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
  defaultValue: 'sb_publishable_1m88DEZoueNHd8uxdWBIkQ_94mJU8uN',
);

final Stopwatch _startupStopwatch = Stopwatch();

void main() {
  _startupStopwatch.start();
  final binding = WidgetsFlutterBinding.ensureInitialized();
  runApp(const _StartupApp());
  binding.addPostFrameCallback((_) {
    debugPrint(
      'BAKENYE loading frame: ${_startupStopwatch.elapsedMilliseconds} ms',
    );
  });
}

class _StartupApp extends StatefulWidget {
  const _StartupApp();
  @override
  State<_StartupApp> createState() => _StartupAppState();
}

class _StartupAppState extends State<_StartupApp> {
  late final Future<bool> _startup = _initialize();

  Future<bool> _initialize() async {
    final preferences = Future.wait([SoundPreferences.load(), ThemePreferences.load()]);
    final backend = () async {
      try {
        await Supabase.initialize(url: _supabaseUrl, publishableKey: _supabasePublishableKey);
        return true;
      } catch (_) {
        return false;
      }
    }();
    await preferences;
    return backend;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _startup,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF142B45), primary: const Color(0xFF142B45),
            secondary: const Color(0xFFD6A84F))),
          home: const Scaffold(
            backgroundColor: Color(0xFFF7F5EF),
            body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.account_balance_rounded, size: 54, color: Color(0xFF142B45)),
              SizedBox(height: 14),
              Text('BAKENYE', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2,
                color: Color(0xFF142B45))),
              SizedBox(height: 18),
              SizedBox(width: 150, child: LinearProgressIndicator()),
            ])),
          ),
        );
      }
      return BakenyeApp(supabaseConfigured: snapshot.data == true);
    },
  );
}

class BakenyeApp extends StatefulWidget {
  const BakenyeApp({super.key, this.supabaseConfigured = false});

  final bool supabaseConfigured;

  @override
  State<BakenyeApp> createState() => _BakenyeAppState();
}

class _BakenyeAppState extends State<BakenyeApp> {
  ThemeMode _themeMode = ThemePreferences.mode;
  LearningSyncService? _learningSyncService;

  @override
  void initState() {
    super.initState();
    if (widget.supabaseConfigured) {
      _learningSyncService = LearningSyncService(Supabase.instance.client);
      unawaited(_learningSyncService!.start());
    }
  }

  @override
  void dispose() {
    unawaited(_learningSyncService?.dispose());
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _startupStopwatch.isRunning) {
        _startupStopwatch.stop();
        debugPrint(
          'BAKENYE app ready: ${_startupStopwatch.elapsedMilliseconds} ms',
        );
      }
    });
  }

  Future<void> _setThemeMode(ThemeMode mode) async {
    await ThemePreferences.setMode(mode);
    if (mounted) setState(() => _themeMode = mode);
  }

  @override
  Widget build(BuildContext context) {
    const navy = Color(0xFF142B45);
    const gold = Color(0xFFD6A84F);
    final lightScheme = ColorScheme.fromSeed(
      seedColor: navy,
      primary: navy,
      secondary: gold,
      surface: const Color(0xFFF7F5EF),
      brightness: Brightness.light,
    );
    final darkScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF9CB9D8),
      primary: const Color(0xFFB7CDE5),
      secondary: gold,
      surface: const Color(0xFF1B2A3A),
      brightness: Brightness.dark,
    );

    return MaterialApp(
      title: 'Bakenye',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: lightScheme,
        scaffoldBackgroundColor: const Color(0xFFF7F5EF),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF7F5EF),
          foregroundColor: navy,
          elevation: 0,
          centerTitle: false,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: darkScheme,
        scaffoldBackgroundColor: const Color(0xFF0D1B2A),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF111A24),
          foregroundColor: Color(0xFFF3F6FA),
          elevation: 0,
          centerTitle: false,
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFF1C2733),
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        navigationBarTheme: const NavigationBarThemeData(
          backgroundColor: Color(0xFF1C2733),
          indicatorColor: Color(0xFF34485D),
        ),
        dividerColor: const Color(0xFF344252),
      ),
      home: BakenyeShell(
        supabaseConfigured: widget.supabaseConfigured,
        onThemeChanged: _setThemeMode,
        themeMode: _themeMode,
      ),
    );
  }
}

class BakenyeShell extends StatefulWidget {
  const BakenyeShell({super.key, this.supabaseConfigured = false, required this.onThemeChanged, required this.themeMode});

  final bool supabaseConfigured;
  final ValueChanged<ThemeMode> onThemeChanged;
  final ThemeMode themeMode;

  @override
  State<BakenyeShell> createState() => _BakenyeShellState();
}

class _BakenyeShellState extends State<BakenyeShell> {
  int _selectedIndex = 0;
  final Set<int> _visitedIndices = {0};
  void _selectTab(int index) => setState(() {
    _selectedIndex = index;
    _visitedIndices.add(index);
  });
  bool _soundsEnabled = SoundPreferences.enabled;

  Future<void> _toggleSounds() async {
    final next = !_soundsEnabled;
    await SoundPreferences.setEnabled(next);
    if (mounted) setState(() => _soundsEnabled = next);
    if (mounted) _showNotice(context, next ? 'Sound effects enabled.' : 'Sound effects muted.');
  }

  void _showAppMenu() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(
                leading: Icon(Icons.account_balance_rounded, size: 30),
                title: Text('BAKENYE', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.5)),
                subtitle: Text('Language, heritage and community'),
              ),
              const Divider(),
              for (var i = 0; i < _destinations.length; i++)
                ListTile(
                  leading: _destinations[i].icon,
                  title: Text(_destinations[i].label),
                  trailing: _selectedIndex == i ? const Icon(Icons.check_rounded) : null,
                  selected: _selectedIndex == i,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _selectTab(i);
                  },
                ),
              const Divider(),
              ListTile(
                leading: Icon(widget.themeMode == ThemeMode.dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded),
                title: Text(widget.themeMode == ThemeMode.dark ? 'Light appearance' : 'Dark appearance'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  widget.onThemeChanged(widget.themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark);
                },
              ),
              ListTile(
                leading: Icon(_soundsEnabled ? Icons.volume_off_rounded : Icons.volume_up_rounded),
                title: Text(_soundsEnabled ? 'Mute sound effects' : 'Enable sound effects'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _toggleSounds();
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  static const _destinations = <NavigationDestination>[
    NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
    NavigationDestination(icon: Icon(Icons.school_outlined), selectedIcon: Icon(Icons.school_rounded), label: 'Learn'),
    NavigationDestination(icon: Icon(Icons.explore_outlined), selectedIcon: Icon(Icons.explore_rounded), label: 'Explore'),
    NavigationDestination(icon: Icon(Icons.library_music_outlined), selectedIcon: Icon(Icons.library_music_rounded), label: 'Music'),
    NavigationDestination(icon: Icon(Icons.play_circle_outline_rounded), selectedIcon: Icon(Icons.play_circle_fill_rounded), label: 'Videos'),
    NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups_rounded), label: 'Community'),
    NavigationDestination(icon: Icon(Icons.newspaper_outlined), selectedIcon: Icon(Icons.newspaper_rounded), label: 'News'),
    NavigationDestination(icon: Icon(Icons.person_outline_rounded), selectedIcon: Icon(Icons.person_rounded), label: 'Profile'),
  ];

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      if (_visitedIndices.contains(0)) HomePage(onNavigate: _selectTab) else const SizedBox.shrink(),
      if (_visitedIndices.contains(1)) LearningPage(supabaseConfigured: widget.supabaseConfigured) else const SizedBox.shrink(),
      if (_visitedIndices.contains(2)) ExplorePage(supabaseConfigured: widget.supabaseConfigured) else const SizedBox.shrink(),
      if (_visitedIndices.contains(3)) const LukenyeMusicPage() else const SizedBox.shrink(),
      if (_visitedIndices.contains(4)) VideosPage(supabaseConfigured: widget.supabaseConfigured) else const SizedBox.shrink(),
      if (_visitedIndices.contains(5)) CommunityPage(supabaseConfigured: widget.supabaseConfigured) else const SizedBox.shrink(),
      if (_visitedIndices.contains(6)) NewsPage(supabaseConfigured: widget.supabaseConfigured) else const SizedBox.shrink(),
      if (_visitedIndices.contains(7)) ProfilePage(supabaseConfigured: widget.supabaseConfigured) else const SizedBox.shrink(),
    ];
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Open app menu',
          icon: const Icon(Icons.menu_rounded),
          onPressed: _showAppMenu,
        ),
        title: const Text('BAKENYE', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2)),
        actions: [
          IconButton(tooltip: widget.themeMode == ThemeMode.dark ? 'Switch to light theme' : 'Switch to dark theme',
            onPressed: () => widget.onThemeChanged(widget.themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark),
            icon: Icon(widget.themeMode == ThemeMode.dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded)),
          IconButton(tooltip: _soundsEnabled ? 'Mute sound effects' : 'Enable sound effects',
            onPressed: _toggleSounds, icon: Icon(_soundsEnabled ? Icons.volume_up_rounded : Icons.volume_off_rounded)),
          IconButton(tooltip: 'Notifications', onPressed: () => _showNotice(context, 'No new notifications.'),
            icon: const Icon(Icons.notifications_none_rounded)),
        ],
      ),
      body: LayoutBuilder(builder: (context, constraints) {
        final desktop = constraints.maxWidth >= 900;
        final content = IndexedStack(index: _selectedIndex, children: pages);
        if (!desktop) return content;
        return Row(children: [
          NavigationRail(selectedIndex: _selectedIndex,
            onDestinationSelected: _selectTab,
            labelType: constraints.maxWidth >= 1200 ? NavigationRailLabelType.none : NavigationRailLabelType.all,
            extended: constraints.maxWidth >= 1200,
            destinations: _destinations.map((d) => NavigationRailDestination(
              icon: d.icon, selectedIcon: d.selectedIcon, label: Text(d.label))).toList()),
          const VerticalDivider(width: 1, thickness: 1),
          Expanded(child: content),
        ]);
      }),
      bottomNavigationBar: MediaQuery.sizeOf(context).width >= 900
          ? null
           : NavigationBar(selectedIndex: _selectedIndex < 4 ? _selectedIndex : 4,
              onDestinationSelected: (index) {
                if (index < 4) {
                  _selectTab(index);
                } else {
                  showModalBottomSheet<void>(context: context, builder: (sheetContext) => SafeArea(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      for (final i in [4, 5, 6, 7])
                        ListTile(leading: _destinations[i].icon, title: Text(_destinations[i].label),
                          selected: _selectedIndex == i, onTap: () {
                            Navigator.of(sheetContext).pop();
                            _selectTab(i);
                          }),
                    ]),
                  ));
                }
              },
              destinations: [
                ..._destinations.take(4),
                const NavigationDestination(icon: Icon(Icons.more_horiz), label: 'More'),
              ]),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.onNavigate});

  final ValueChanged<int> onNavigate;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: const Color(0xFF142B45),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('OUR LANGUAGE. OUR HERITAGE.',
                  style: TextStyle(
                    color: Color(0xFFD6A84F),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.4,
                  )),
              const SizedBox(height: 14),
              const Text(
                'Keep the Bakenye story alive.',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 27,
                  height: 1.15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Learn, connect and preserve our heritage.',
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFD6A84F),
                      foregroundColor: const Color(0xFF142B45),
                    ),
                    onPressed: () => onNavigate(1),
                    icon: const Icon(Icons.school_rounded),
                    label: const Text('Explore lessons'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white70),
                    ),
                    onPressed: () => onNavigate(3),
                    icon: const Icon(Icons.library_music_rounded),
                    label: const Text('Listen to Lukenye'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const _SectionHeading(title: 'Continue your journey'),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.school_rounded, color: colors.primary, size: 26),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text('Learn Lukenye',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                Text(
                  'Browse published courses, complete short lessons and build your learning progress.',
                  style: TextStyle(color: colors.onSurfaceVariant, height: 1.45),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => onNavigate(1),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Start learning'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        const _SectionHeading(title: 'Explore Bakenye'),
        const SizedBox(height: 10),
        _HomeDestinationCard(
          icon: Icons.account_balance_rounded,
          title: 'Heritage & culture',
          subtitle: 'Explore reviewed collections, traditions and community stories.',
          onTap: () => onNavigate(2),
        ),
        const SizedBox(height: 10),
        _HomeDestinationCard(
          icon: Icons.library_music_rounded,
          title: 'Lukenye music',
          subtitle: 'Listen to music and audio shared in the app.',
          onTap: () => onNavigate(3),
        ),
        const SizedBox(height: 10),
        _HomeDestinationCard(
          icon: Icons.groups_rounded,
          title: 'Community hub',
          subtitle: 'Join moderated discussions and find cultural events.',
          onTap: () => onNavigate(5),
        ),
        const SizedBox(height: 10),
        _HomeDestinationCard(
          icon: Icons.newspaper_rounded,
          title: 'Bakenye News',
          subtitle: 'Read verified updates and announcements.',
          onTap: () => onNavigate(6),
        ),
        const SizedBox(height: 10),
        _HomeDestinationCard(
          icon: Icons.play_circle_fill_rounded,
          title: 'Community videos',
          subtitle: 'Watch short clips shared by the community.',
          onTap: () => onNavigate(4),
        ),
        const SizedBox(height: 20),
        Text(
          'Learning progress and achievements are based on published lessons and server-saved activity. Sign in from Profile to sync your progress.',
          style: TextStyle(color: colors.onSurfaceVariant, height: 1.45, fontSize: 12),
        ),
      ],
    );
  }
}

class _HomeDestinationCard extends StatelessWidget {
  const _HomeDestinationCard({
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
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          leading: Icon(icon, color: Theme.of(context).colorScheme.primary, size: 26),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(subtitle),
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      );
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
              style: TextStyle(color: Color(0xFF667085))),
          const SizedBox(height: 16),
          _CourseCard(
            title: 'Lukenye foundations',
            subtitle: 'A guided starting point for new learners.',
            lessons: '2 lessons · Beginner',
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const CoursePage(),
            )),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const VocabularyPage(supabaseConfigured: false),
            )),
            icon: const Icon(Icons.record_voice_over_rounded),
            label: const Text('Vocabulary & phrases'),
          ),
          const SizedBox(height: 14),
          const _InfoNote(
            text: 'PRODUCT PREVIEW · These sample screens are demonstration content, not published Lukenye lessons. Browse without an account; sign-in is required to save and sync progress.',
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
            const Text('Welcome to Bakenye',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold,
                    color: Color(0xFF142B45))),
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
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFFE8EBF0)),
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
            color: const Color(0xFF142B45),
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
          color: const Color(0xFFFFF7E8),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFF1E2C4)),
        ),
        child: Text(text,
            style: const TextStyle(color: Color(0xFF604B2B), height: 1.45)),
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
            style: TextStyle(color: Color(0xFF667085), height: 1.5),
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
              color: const Color(0xFFFFF7E8),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFF1E2C4)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.verified_user_outlined,
                    color: Color(0xFF8A6A2E)),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Respect comes first. Cultural and language material '
                    'will only be published with appropriate sources, '
                    'community review and permission.',
                    style: TextStyle(
                      color: Color(0xFF604B2B),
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
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(17),
          side: const BorderSide(color: Color(0xFFE8EBF0)),
        ),
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFF1F3F7),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: const Color(0xFF142B45)),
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

void _showNotice(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message)),
  );
}

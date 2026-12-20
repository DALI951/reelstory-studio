import 'dart:async';

import 'package:flutter/material.dart';

import 'screens/continue_reel_screen.dart';
import 'screens/create_story_screen.dart';
import 'screens/jobs_screen.dart';
import 'screens/settings_screen.dart';
import 'services/settings_store.dart';
import 'services/share_receiver_service.dart';
import 'services/update_service.dart';
import 'theme/studio_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ReelStoryApp());
}

class ReelStoryApp extends StatefulWidget {
  const ReelStoryApp({
    super.key,
    this.shareReceiver,
    this.settingsStore,
    this.checkUpdatesOnStart = true,
    this.autoStartOnSharedLink = true,
  });

  final ShareReceiverService? shareReceiver;
  final SettingsStore? settingsStore;
  final bool checkUpdatesOnStart;
  final bool autoStartOnSharedLink;

  @override
  State<ReelStoryApp> createState() => _ReelStoryAppState();
}

class _ReelStoryAppState extends State<ReelStoryApp> {
  late final SettingsStore _settingsStore;
  late final ShareReceiverService _shareReceiver;
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  StreamSubscription<String>? _shareSub;

  int _selectedIndex = 0;
  String? _incomingSharedUrl;

  @override
  void initState() {
    super.initState();
    _settingsStore = widget.settingsStore ?? SettingsStore();
    _shareReceiver = widget.shareReceiver ?? ShareReceiverService();
    _settingsStore.addListener(_onSettingsChanged);
    _settingsStore.load();

    _shareSub = _shareReceiver.sharedUrls.listen(_handleIncomingUrl);
    _shareReceiver.initialize();

    if (widget.checkUpdatesOnStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _navKey.currentContext;
        if (ctx != null && ctx.mounted) {
          UpdateService().checkAndPrompt(ctx);
        }
      });
    }
  }

  void _onSettingsChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _handleIncomingUrl(String url) {
    if (!mounted) return;
    setState(() {
      _incomingSharedUrl = url;
      _selectedIndex = 0;
    });
  }

  @override
  void dispose() {
    _shareSub?.cancel();
    _settingsStore.removeListener(_onSettingsChanged);
    if (widget.shareReceiver == null) {
      _shareReceiver.dispose();
    }
    if (widget.settingsStore == null) {
      _settingsStore.dispose();
    }
    super.dispose();
  }

  void _openJobsTab() {
    setState(() => _selectedIndex = 2);
  }

  @override
  Widget build(BuildContext context) {
    final screens = <Widget>[
      ContinueReelScreen(
        backendUrl: _settingsStore.backendUrl,
        sharedReelUrl: _incomingSharedUrl,
        autoStartDefault: widget.autoStartOnSharedLink,
        onJobCreated: _openJobsTab,
      ),
      CreateStoryScreen(
        backendUrl: _settingsStore.backendUrl,
        onJobCreated: _openJobsTab,
      ),
      JobsScreen(
        backendUrl: _settingsStore.backendUrl,
        isActive: _selectedIndex == 2,
      ),
      SettingsScreen(
        settingsStore: _settingsStore,
      ),
    ];

    return MaterialApp(
      navigatorKey: _navKey,
      title: 'ReelStory Studio',
      debugShowCheckedModeBanner: false,
      theme: StudioTheme.darkTheme,
      home: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 840;
          return Scaffold(
            appBar: AppBar(
              titleSpacing: 16,
              title: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.asset(
                      'assets/icon/app_icon.png',
                      width: 34,
                      height: 34,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          gradient: StudioTheme.brandGradient,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'ReelStory Studio',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      fontSize: 19,
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (isWide)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF17213B),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: StudioTheme.borderSubtle),
                      ),
                      child: const Text(
                        '9:16 AI VIDEO STUDIO',
                        style: TextStyle(
                          color: StudioTheme.accentCyan,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.7,
                        ),
                      ),
                    ),
                ],
              ),
              bottom: const PreferredSize(
                preferredSize: Size.fromHeight(1),
                child: Divider(height: 1),
              ),
            ),
            body: Row(
              children: [
                if (isWide) ...[
                  NavigationRail(
                    selectedIndex: _selectedIndex,
                    onDestinationSelected: (i) =>
                        setState(() => _selectedIndex = i),
                    labelType: NavigationRailLabelType.all,
                    minWidth: 92,
                    destinations: const [
                      NavigationRailDestination(
                        icon: Icon(Icons.smart_display_outlined),
                        selectedIcon: Icon(Icons.smart_display),
                        label: Text('Continue'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.auto_stories_outlined),
                        selectedIcon: Icon(Icons.auto_stories),
                        label: Text('Create Story'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.movie_filter_outlined),
                        selectedIcon: Icon(Icons.movie_filter),
                        label: Text('Jobs'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.settings_outlined),
                        selectedIcon: Icon(Icons.settings),
                        label: Text('Settings'),
                      ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                ],
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 920),
                      child: IndexedStack(
                        index: _selectedIndex,
                        children: screens,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            bottomNavigationBar: isWide
                ? null
                : NavigationBar(
                    selectedIndex: _selectedIndex,
                    onDestinationSelected: (i) =>
                        setState(() => _selectedIndex = i),
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.smart_display_outlined),
                        selectedIcon: Icon(Icons.smart_display),
                        label: 'Continue',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.auto_stories_outlined),
                        selectedIcon: Icon(Icons.auto_stories),
                        label: 'Create',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.movie_filter_outlined),
                        selectedIcon: Icon(Icons.movie_filter),
                        label: 'Jobs',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.settings_outlined),
                        selectedIcon: Icon(Icons.settings),
                        label: 'Settings',
                      ),
                    ],
                  ),
          );
        },
      ),
    );
  }
}

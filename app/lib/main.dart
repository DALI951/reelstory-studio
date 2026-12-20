import 'dart:async';

import 'package:flutter/material.dart';

import 'screens/continue_reel_screen.dart';
import 'screens/create_story_screen.dart';
import 'screens/jobs_screen.dart';
import 'screens/settings_screen.dart';
import 'services/settings_store.dart';
import 'services/share_receiver_service.dart';
import 'services/update_service.dart';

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
      _selectedIndex = 0; // Jump straight to Continue tab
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
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF6C5CE7),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 840;
          return Scaffold(
            appBar: AppBar(
              title: const Text('ReelStory Studio'),
              centerTitle: false,
            ),
            body: Row(
              children: [
                if (isWide)
                  NavigationRail(
                    selectedIndex: _selectedIndex,
                    onDestinationSelected: (i) =>
                        setState(() => _selectedIndex = i),
                    labelType: NavigationRailLabelType.all,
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
                Expanded(
                  child: IndexedStack(
                    index: _selectedIndex,
                    children: screens,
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

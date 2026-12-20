import 'dart:async';

import 'package:flutter/material.dart';

import 'screens/continue_reel_screen.dart';
import 'screens/create_story_screen.dart';
import 'screens/jobs_screen.dart';
import 'screens/parkour_screen.dart';
import 'screens/settings_screen.dart';
import 'services/job_monitor_service.dart';
import 'services/local_backend_manager.dart';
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
    this.enableBackgroundServices = true,
  });

  final ShareReceiverService? shareReceiver;
  final SettingsStore? settingsStore;
  final bool checkUpdatesOnStart;
  final bool autoStartOnSharedLink;
  final bool enableBackgroundServices;

  @override
  State<ReelStoryApp> createState() => _ReelStoryAppState();
}

class _ReelStoryAppState extends State<ReelStoryApp> {
  late final SettingsStore _settingsStore;
  late final ShareReceiverService _shareReceiver;
  final LocalBackendManager _localBackend = LocalBackendManager();
  final JobMonitorService _jobMonitor = JobMonitorService();
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();
  StreamSubscription<String>? _shareSub;

  int _selectedIndex = 0;
  String? _incomingSharedUrl;

  @override
  void initState() {
    super.initState();
    _settingsStore = widget.settingsStore ?? SettingsStore();
    _shareReceiver = widget.shareReceiver ?? ShareReceiverService();
    _settingsStore.addListener(_onSettingsChanged);
    _jobMonitor.addListener(_onJobMonitorChanged);

    _jobMonitor.onInAppAlert = (title, message, isError) {
      _messengerKey.currentState?.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 5),
          content: Text('$title — $message'),
          action: SnackBarAction(
            label: 'VIEW',
            onPressed: _openJobsTab,
          ),
        ),
      );
    };

    _bootServices();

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

  Future<void> _bootServices() async {
    await _settingsStore.load();
    if (!widget.enableBackgroundServices) return;

    await _jobMonitor.requestNotificationPermission();

    if (_localBackend.isDesktopWindows) {
      // Automatically start the bundled Windows backend engine in the background
      unawaited(_localBackend.ensureLocalBackendRunning());
    }

    _jobMonitor.configure(
      backendUrl: _settingsStore.backendUrl,
      startPolling: true,
    );
  }

  void _onSettingsChanged() {
    if (widget.enableBackgroundServices) {
      _jobMonitor.configure(
        backendUrl: _settingsStore.backendUrl,
        startPolling: true,
      );
    }
    if (mounted) setState(() {});
  }

  void _onJobMonitorChanged() {
    if (mounted) setState(() {});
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
    _jobMonitor.removeListener(_onJobMonitorChanged);
    _jobMonitor.dispose();
    _localBackend.dispose();
    if (widget.shareReceiver == null) {
      _shareReceiver.dispose();
    }
    if (widget.settingsStore == null) {
      _settingsStore.dispose();
    }
    super.dispose();
  }

  void _openJobsTab() {
    _jobMonitor.refreshNow();
    setState(() => _selectedIndex = 3);
  }

  void _openSettingsTab() {
    setState(() => _selectedIndex = 4);
  }

  Widget _jobsIcon(bool selected) {
    final activeCount = _jobMonitor.activeJobCount;
    final icon = Icon(
      selected ? Icons.movie_filter : Icons.movie_filter_outlined,
    );
    if (activeCount <= 0) return icon;
    return Badge(
      label: Text('$activeCount'),
      child: icon,
    );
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
      ParkourScreen(
        backendUrl: _settingsStore.backendUrl,
      ),
      JobsScreen(
        backendUrl: _settingsStore.backendUrl,
        jobMonitor: _jobMonitor,
        onOpenSettings: _openSettingsTab,
      ),
      SettingsScreen(
        settingsStore: _settingsStore,
        localBackend: _localBackend,
      ),
    ];

    return MaterialApp(
      navigatorKey: _navKey,
      scaffoldMessengerKey: _messengerKey,
      title: 'ReelStory Studio',
      debugShowCheckedModeBanner: false,
      theme: StudioTheme.darkTheme,
      home: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 860;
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
                  const Expanded(
                    child: Text(
                      'ReelStory Studio',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        fontSize: 19,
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
                    destinations: [
                      const NavigationRailDestination(
                        icon: Icon(Icons.smart_display_outlined),
                        selectedIcon: Icon(Icons.smart_display),
                        label: Text('Continue'),
                      ),
                      const NavigationRailDestination(
                        icon: Icon(Icons.auto_stories_outlined),
                        selectedIcon: Icon(Icons.auto_stories),
                        label: Text('Create'),
                      ),
                      const NavigationRailDestination(
                        icon: Icon(Icons.landscape_outlined),
                        selectedIcon: Icon(Icons.landscape),
                        label: Text('Parkour'),
                      ),
                      NavigationRailDestination(
                        icon: _jobsIcon(false),
                        selectedIcon: _jobsIcon(true),
                        label: const Text('Jobs'),
                      ),
                      const NavigationRailDestination(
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
                      constraints: const BoxConstraints(maxWidth: 900),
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
                    destinations: [
                      const NavigationDestination(
                        icon: Icon(Icons.smart_display_outlined),
                        selectedIcon: Icon(Icons.smart_display),
                        label: 'Continue',
                      ),
                      const NavigationDestination(
                        icon: Icon(Icons.auto_stories_outlined),
                        selectedIcon: Icon(Icons.auto_stories),
                        label: 'Create',
                      ),
                      const NavigationDestination(
                        icon: Icon(Icons.landscape_outlined),
                        selectedIcon: Icon(Icons.landscape),
                        label: 'Parkour',
                      ),
                      NavigationDestination(
                        icon: _jobsIcon(false),
                        selectedIcon: _jobsIcon(true),
                        label: 'Jobs',
                      ),
                      const NavigationDestination(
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

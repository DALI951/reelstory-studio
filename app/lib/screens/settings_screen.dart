import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';
import '../services/api_client.dart';
import '../services/local_backend_manager.dart';
import '../services/settings_store.dart';
import '../services/update_service.dart';
import '../theme/studio_theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.settingsStore,
    required this.localBackend,
  });

  final SettingsStore settingsStore;
  final LocalBackendManager localBackend;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _urlController;
  final TextEditingController _geminiKeyController = TextEditingController();
  final TextEditingController _elevenKeyController = TextEditingController();

  HealthInfo? _health;
  String? _healthError;
  bool _checkingHealth = false;
  bool _scanningWifi = false;
  bool _savingKeys = false;
  bool _checkingUpdate = false;
  bool _obscureKeys = true;
  bool _hasGeminiKey = false;
  bool _hasElevenKey = false;
  String _appVersion = '1.2.0';

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.settingsStore.backendUrl);
    widget.localBackend.addListener(_onLocalBackendChanged);
    _loadAppVersion();
    _loadKeyStatus();
    _runHealthCheck(silent: true);
  }

  void _onLocalBackendChanged() {
    if (mounted) {
      setState(() {});
      if (widget.localBackend.isRunning && _health == null) {
        _runHealthCheck(silent: true);
      }
    }
  }

  Future<void> _loadAppVersion() async {
    final ver = await UpdateService().getCurrentVersion();
    if (mounted) setState(() => _appVersion = ver);
  }

  Future<void> _loadKeyStatus() async {
    try {
      final api = ReelStoryApiClient(baseUrl: widget.settingsStore.backendUrl);
      final data = await api.getKeyStatus();
      if (!mounted) return;
      setState(() {
        _hasGeminiKey = data['has_gemini_key'] == true;
        _hasElevenKey = data['has_elevenlabs_key'] == true;
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    widget.localBackend.removeListener(_onLocalBackendChanged);
    _urlController.dispose();
    _geminiKeyController.dispose();
    _elevenKeyController.dispose();
    super.dispose();
  }

  Future<void> _saveUrl() async {
    await widget.settingsStore.setBackendUrl(_urlController.text);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Saved engine URL: ${widget.settingsStore.backendUrl}'),
      ),
    );
    await _runHealthCheck();
    await _loadKeyStatus();
  }

  Future<void> _runHealthCheck({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _checkingHealth = true;
        _healthError = null;
      });
    }
    try {
      final api = ReelStoryApiClient(baseUrl: _urlController.text.trim());
      final info = await api.checkHealth();
      if (!mounted) return;
      setState(() {
        _health = info;
        _healthError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _health = null;
        _healthError = silent ? null : e.toString();
      });
    } finally {
      if (mounted && !silent) {
        setState(() => _checkingHealth = false);
      }
    }
  }

  Future<void> _scanWifiForPc() async {
    setState(() => _scanningWifi = true);
    try {
      final found = await widget.localBackend.discoverPcBackendOnWifi();
      if (!mounted) return;
      if (found != null) {
        _urlController.text = found;
        await widget.settingsStore.setBackendUrl(found);
        await _runHealthCheck();
        await _loadKeyStatus();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Found PC Studio at $found!')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No PC Studio found on this Wi-Fi. Make sure ReelStory Studio is open on your PC on the same Wi-Fi.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _scanningWifi = false);
    }
  }

  Future<void> _saveApiKeys() async {
    setState(() => _savingKeys = true);
    try {
      final api = ReelStoryApiClient(baseUrl: widget.settingsStore.backendUrl);
      final res = await api.saveKeys(
        geminiApiKey: _geminiKeyController.text.trim().isNotEmpty
            ? _geminiKeyController.text.trim()
            : null,
        elevenLabsApiKey: _elevenKeyController.text.trim().isNotEmpty
            ? _elevenKeyController.text.trim()
            : null,
      );
      if (!mounted) return;
      _geminiKeyController.clear();
      _elevenKeyController.clear();
      setState(() {
        _hasGeminiKey = res['has_gemini_key'] == true;
        _hasElevenKey = res['has_elevenlabs_key'] == true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('API keys saved securely to engine!')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save keys: $e')),
      );
    } finally {
      if (mounted) setState(() => _savingKeys = false);
    }
  }

  Future<void> _checkForUpdates() async {
    setState(() => _checkingUpdate = true);
    try {
      await UpdateService().checkAndPrompt(context, force: true);
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  Future<void> _copyText(String value, String label) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label copied: $value')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isConnected = _health != null;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const StudioHeroBanner(
          badgeText: 'ENGINE • WI-FI SYNC • UPDATES',
          title: 'Studio Settings',
          subtitle:
              'On Windows, the built-in engine starts automatically. On Android, tap Find PC on Wi-Fi or enter your server URL once.',
          icon: Icons.tune_rounded,
        ),
        const SizedBox(height: 18),

        // 1. Engine & Connection Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Engine & Connection',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: StudioTheme.textPrimary,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isConnected
                            ? const Color(0xFF0E3A2D)
                            : const Color(0xFF3E1625),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: isConnected
                              ? StudioTheme.accentEmerald
                              : StudioTheme.dangerCoral,
                        ),
                      ),
                      child: Text(
                        isConnected ? 'CONNECTED' : 'OFFLINE',
                        style: TextStyle(
                          color: isConnected
                              ? StudioTheme.accentEmerald
                              : StudioTheme.dangerCoral,
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Windows built-in engine controls & Phone Wi-Fi link
                if (widget.localBackend.isDesktopWindows) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: StudioTheme.bgSurfaceElevated,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: StudioTheme.borderSubtle),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Built-in PC Engine',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: StudioTheme.accentCyan,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.localBackend.statusMessage,
                          style: const TextStyle(
                            color: StudioTheme.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.tonalIcon(
                            onPressed: widget.localBackend.isStarting
                                ? null
                                : () async {
                                    await widget.localBackend
                                        .ensureLocalBackendRunning();
                                    await _runHealthCheck();
                                    await _loadKeyStatus();
                                  },
                            icon: widget.localBackend.isStarting
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.play_arrow_rounded),
                            label: Text(
                              widget.localBackend.isStarting
                                  ? 'Starting Built-in Engine...'
                                  : (widget.localBackend.isRunning
                                      ? 'Verify Local Engine'
                                      : 'Start Built-in Local Engine'),
                            ),
                          ),
                        ),
                        if (widget.localBackend.lanUrls.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          const Text(
                            'Connect your Android phone on the same Wi-Fi:',
                            style: TextStyle(
                              color: StudioTheme.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          ...widget.localBackend.lanUrls.map(
                            (lanUrl) => Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: SelectableText(
                                      lanUrl,
                                      style: const TextStyle(
                                        color: StudioTheme.accentEmerald,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                  TextButton.icon(
                                    onPressed: () =>
                                        _copyText(lanUrl, 'Wi-Fi URL'),
                                    icon: const Icon(Icons.copy, size: 16),
                                    label: const Text('Copy'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ] else ...[
                  // Android / Mobile Wi-Fi auto-discovery
                  StudioGradientButton(
                    onPressed: _scanningWifi ? null : _scanWifiForPc,
                    loading: _scanningWifi,
                    icon: Icons.wifi_find_rounded,
                    label: _scanningWifi
                        ? 'Scanning Wi-Fi for PC Studio...'
                        : 'Auto-Find PC Studio on Wi-Fi',
                  ),
                  const SizedBox(height: 14),
                ],

                TextField(
                  controller: _urlController,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Engine URL',
                    hintText: 'http://192.168.0.106:8000',
                    prefixIcon: Icon(Icons.dns_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: _saveUrl,
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('Save & Connect'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _checkingHealth ? null : _runHealthCheck,
                      icon: _checkingHealth
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.health_and_safety_outlined),
                      label: const Text('Test Health'),
                    ),
                  ],
                ),
                if (_health != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0E2B25),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF1F6A58)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Engine Ready (${_health!.appEnv})',
                          style: const TextStyle(
                            color: StudioTheme.accentEmerald,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text('Gemini Model: ${_health!.geminiModel}'),
                        Text('Parkour Clips: ${_health!.parkourClips}'),
                        Text(
                          'Voices: ${_health!.availableTtsProviders.join(', ')}',
                        ),
                      ],
                    ),
                  ),
                ],
                if (_healthError != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF3E1523),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: StudioTheme.dangerCoral),
                    ),
                    child: Text(
                      'Could not reach ${_urlController.text.trim()}.\n'
                      'Make sure ReelStory Studio is running on your PC (or check your server URL).',
                      style: const TextStyle(
                        color: Color(0xFFFFD6DE),
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // 2. Optional API Keys Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'AI & Voice Keys (Optional)',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: StudioTheme.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: _obscureKeys ? 'Show keys' : 'Hide keys',
                      onPressed: () =>
                          setState(() => _obscureKeys = !_obscureKeys),
                      icon: Icon(
                        _obscureKeys
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Custom Script mode + Edge Free voices work with NO keys. '
                  'Add keys here only if you want built-in Gemini writing or ElevenLabs voice cloning.',
                  style: TextStyle(
                    color: StudioTheme.textSecondary,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _geminiKeyController,
                  obscureText: _obscureKeys,
                  decoration: InputDecoration(
                    labelText: _hasGeminiKey
                        ? 'GEMINI_API_KEY (Saved — enter new to replace)'
                        : 'GEMINI_API_KEY (Optional)',
                    prefixIcon: const Icon(Icons.key_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _elevenKeyController,
                  obscureText: _obscureKeys,
                  decoration: InputDecoration(
                    labelText: _hasElevenKey
                        ? 'ELEVENLABS_API_KEY (Saved — enter new to replace)'
                        : 'ELEVENLABS_API_KEY (Optional)',
                    prefixIcon: const Icon(Icons.record_voice_over_rounded),
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.tonalIcon(
                  onPressed: _savingKeys ? null : _saveApiKeys,
                  icon: _savingKeys
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.lock_outline_rounded),
                  label: Text(_savingKeys ? 'Saving...' : 'Save Keys to Engine'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // 3. App Updates Card (clean vertical layout — no cramped trailing!)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.system_update_rounded,
                      color: StudioTheme.accentCyan,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'ReelStory Studio v$_appVersion',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: StudioTheme.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Checks GitHub Releases (DALI951/reelstory-studio) and installs APK or Windows Setup.exe updates automatically.',
                  style: TextStyle(
                    color: StudioTheme.textSecondary,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.tonalIcon(
                  onPressed: _checkingUpdate ? null : _checkForUpdates,
                  icon: _checkingUpdate
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded),
                  label: Text(
                    _checkingUpdate ? 'Checking...' : 'Check Updates',
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

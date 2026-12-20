import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/models.dart';
import '../services/api_client.dart';
import '../services/settings_store.dart';
import '../services/update_service.dart';
import '../theme/studio_theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.settingsStore,
  });

  final SettingsStore settingsStore;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _urlController;
  final TextEditingController _parkourUrlController = TextEditingController();

  HealthInfo? _health;
  String? _healthError;
  bool _checkingHealth = false;
  bool _checkingUpdate = false;
  bool _uploading = false;
  bool _downloadingParkour = false;
  bool _generatingStarter = false;
  String _appVersion = '1.1.0';
  List<ParkourClip> _clips = [];

  static const List<({String title, String subtitle, String url})>
      _parkourSources = [
    (
      title: 'Pexels — Free Vertical Minecraft Parkour',
      subtitle: 'Royalty-free 9:16 portrait MP4s (no login)',
      url:
          'https://www.pexels.com/search/videos/minecraft%20parkour/?orientation=portrait',
    ),
    (
      title: 'YouTube — 9:16 No-Copyright 60fps Parkour',
      subtitle: 'Copy any free clip link and paste below to auto-import',
      url:
          'https://www.youtube.com/results?search_query=vertical+minecraft+parkour+gameplay+9+16+no+copyright+60fps',
    ),
    (
      title: 'Pixabay — Free Vertical Gaming Loops',
      subtitle: 'Free HD vertical background videos',
      url: 'https://pixabay.com/videos/search/minecraft%20parkour/',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.settingsStore.backendUrl);
    _loadClips();
    _loadAppVersion();
  }

  Future<void> _loadAppVersion() async {
    final ver = await UpdateService().getCurrentVersion();
    if (mounted) {
      setState(() => _appVersion = ver);
    }
  }

  Future<void> _checkForUpdates() async {
    setState(() => _checkingUpdate = true);
    try {
      await UpdateService().checkAndPrompt(context, force: true);
    } finally {
      if (mounted) {
        setState(() => _checkingUpdate = false);
      }
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _parkourUrlController.dispose();
    super.dispose();
  }

  Future<void> _saveUrl() async {
    await widget.settingsStore.setBackendUrl(_urlController.text);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Backend URL saved: ${widget.settingsStore.backendUrl}'),
      ),
    );
    await _runHealthCheck();
    await _loadClips();
  }

  Future<void> _runHealthCheck() async {
    setState(() {
      _checkingHealth = true;
      _healthError = null;
    });
    try {
      final api = ReelStoryApiClient(baseUrl: _urlController.text.trim());
      final info = await api.checkHealth();
      if (!mounted) return;
      setState(() => _health = info);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _health = null;
        _healthError = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() => _checkingHealth = false);
      }
    }
  }

  Future<void> _loadClips() async {
    try {
      final api = ReelStoryApiClient(baseUrl: widget.settingsStore.backendUrl);
      final clips = await api.listParkourClips();
      if (!mounted) return;
      setState(() => _clips = clips);
    } catch (_) {}
  }

  Future<void> _openExternalUrl(String url) async {
    final uri = Uri.parse(url);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _importParkourFromUrl() async {
    final url = _parkourUrlController.text.trim();
    if (!url.startsWith('http')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Paste a valid YouTube, TikTok, or direct MP4 URL.'),
        ),
      );
      return;
    }

    setState(() => _downloadingParkour = true);
    try {
      final api = ReelStoryApiClient(baseUrl: widget.settingsStore.backendUrl);
      final clip = await api.downloadParkourFromUrl(url: url);
      if (!mounted) return;
      _parkourUrlController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Imported parkour clip: ${clip.filename}'),
        ),
      );
      await _loadClips();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Parkour download failed: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _downloadingParkour = false);
      }
    }
  }

  Future<void> _generateStarterClip() async {
    setState(() => _generatingStarter = true);
    try {
      final api = ReelStoryApiClient(baseUrl: widget.settingsStore.backendUrl);
      final clip = await api.generateStarterParkour();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Generated starter clip: ${clip.filename}')),
      );
      await _loadClips();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Starter generation failed: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _generatingStarter = false);
      }
    }
  }

  Future<void> _deleteClip(String filename) async {
    try {
      final api = ReelStoryApiClient(baseUrl: widget.settingsStore.backendUrl);
      await api.deleteParkourClip(filename);
      await _loadClips();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Delete failed: $e')),
      );
    }
  }

  Future<void> _uploadParkourClip() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['mp4'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) {
      return;
    }
    final file = picked.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not read bytes from selected MP4.')),
      );
      return;
    }

    setState(() => _uploading = true);
    try {
      final api = ReelStoryApiClient(baseUrl: widget.settingsStore.backendUrl);
      final uploaded = await api.uploadParkourBytes(
        filename: file.name,
        bytes: bytes,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Uploaded parkour clip: ${uploaded.filename}')),
      );
      await _loadClips();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Upload failed: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _uploading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const StudioHeroBanner(
          badgeText: 'BACKEND • PARKOUR LIBRARY • AUTO-UPDATES',
          title: 'Studio Settings',
          subtitle:
              'Connect your backend server, import or browse free 9:16 Minecraft parkour backgrounds, and keep ReelStory Studio up to date.',
          icon: Icons.tune_rounded,
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _urlController,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: 'Backend API Base URL',
            hintText: 'http://192.168.1.50:8000',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.dns_outlined),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _saveUrl,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Save URL'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _checkingHealth ? null : _runHealthCheck,
                icon: _checkingHealth
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.health_and_safety_outlined),
                label: const Text('Health Check'),
              ),
            ),
          ],
        ),
        if (_health != null) ...[
          const SizedBox(height: 14),
          Card(
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Backend Healthy (${_health!.appEnv})',
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text('Gemini Model: ${_health!.geminiModel}'),
                  Text('Mock Mode: ${_health!.mockMode}'),
                  Text('Parkour Clips: ${_health!.parkourClips}'),
                  Text(
                    'Available TTS: ${_health!.availableTtsProviders.join(', ')}',
                  ),
                ],
              ),
            ),
          ),
        ],
        if (_healthError != null) ...[
          const SizedBox(height: 14),
          Card(
            color: Theme.of(context).colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                'Health check failed: $_healthError',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
            ),
          ),
        ],
        const Divider(height: 36),
        Text(
          'Minecraft Parkour Backgrounds',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 6),
        Text(
          'Grab free 9:16 Minecraft parkour clips below, paste a YouTube/TikTok/MP4 link to auto-import & crop to 9:16 on your backend, or upload local MP4s.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Import Parkour Directly from URL',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _parkourUrlController,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'YouTube / TikTok / Direct MP4 Parkour Link',
                    hintText: 'https://www.youtube.com/watch?v=... or direct .mp4',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.download_for_offline_outlined),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed:
                          _downloadingParkour ? null : _importParkourFromUrl,
                      icon: _downloadingParkour
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.cloud_download_outlined),
                      label: Text(
                        _downloadingParkour
                            ? 'Downloading…'
                            : 'Import URL to Server',
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: _uploading ? null : _uploadParkourClip,
                      icon: _uploading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.upload_file),
                      label: const Text('Upload Local MP4'),
                    ),
                    OutlinedButton.icon(
                      onPressed:
                          _generatingStarter ? null : _generateStarterClip,
                      icon: _generatingStarter
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_fix_high),
                      label: const Text('Generate Starter Loop'),
                    ),
                  ],
                ),
                const Divider(height: 24),
                Text(
                  'Browse Free 9:16 Parkour Libraries',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 6),
                ..._parkourSources.map(
                  (src) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.open_in_new, size: 18),
                    title: Text(src.title),
                    subtitle: Text(src.subtitle),
                    onTap: () => _openExternalUrl(src.url),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Installed Parkour Clips (${_clips.length})',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 6),
        if (_clips.isEmpty)
          const Text(
            'No parkour MP4 clips on server yet. Import a link above, upload an MP4, or generate a starter clip.',
          )
        else
          ..._clips.map(
            (clip) => ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.video_file_outlined),
              title: Text(clip.filename),
              subtitle: Text(
                '${(clip.sizeBytes / (1024 * 1024)).toStringAsFixed(2)} MB',
              ),
              trailing: IconButton(
                tooltip: 'Delete clip',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _deleteClip(clip.filename),
              ),
            ),
          ),
        const Divider(height: 36),
        Card(
          child: ListTile(
            leading: const Icon(Icons.system_update_outlined),
            title: Text('ReelStory Studio v$_appVersion'),
            subtitle: const Text(
              'Auto-checks GitHub Releases (DALI951/reelstory-studio) for APK & Windows Setup.exe updates.',
            ),
            trailing: FilledButton.tonal(
              onPressed: _checkingUpdate ? null : _checkForUpdates,
              child: Text(_checkingUpdate ? 'Checking…' : 'Check Updates'),
            ),
          ),
        ),
      ],
    );
  }
}

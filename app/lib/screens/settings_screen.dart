import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/api_client.dart';
import '../services/settings_store.dart';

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
  HealthInfo? _health;
  String? _healthError;
  bool _checkingHealth = false;
  bool _uploading = false;
  List<ParkourClip> _clips = [];

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.settingsStore.backendUrl);
    _loadClips();
  }

  @override
  void dispose() {
    _urlController.dispose();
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
        Text(
          'Studio Settings',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 16),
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
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Parkour Background Clips',
              style: Theme.of(context).textTheme.titleMedium,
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
              label: const Text('Upload 9:16 MP4'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_clips.isEmpty)
          const Text(
            'No parkour MP4 clips listed yet. Upload a 9:16 Minecraft parkour clip or drop files into assets/parkour/.',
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
            ),
          ),
      ],
    );
  }
}

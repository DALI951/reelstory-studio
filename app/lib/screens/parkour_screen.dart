import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/models.dart';
import '../services/api_client.dart';
import '../theme/studio_theme.dart';

class ParkourScreen extends StatefulWidget {
  const ParkourScreen({
    super.key,
    required this.backendUrl,
  });

  final String backendUrl;

  @override
  State<ParkourScreen> createState() => _ParkourScreenState();
}

class _ParkourScreenState extends State<ParkourScreen> {
  final TextEditingController _parkourUrlController = TextEditingController();
  bool _uploading = false;
  bool _downloading = false;
  bool _generatingStarter = false;
  List<ParkourClip> _clips = [];
  String? _loadError;

  static const List<({String title, String subtitle, String url})> _sources = [
    (
      title: 'Pexels — Free Vertical Minecraft Parkour',
      subtitle: 'Direct free 9:16 portrait MP4 downloads (no login needed)',
      url:
          'https://www.pexels.com/search/videos/minecraft%20parkour/?orientation=portrait',
    ),
    (
      title: 'YouTube — 9:16 No-Copyright 60fps Parkour',
      subtitle: 'Copy any free gameplay link and paste above to import directly',
      url:
          'https://www.youtube.com/results?search_query=vertical+minecraft+parkour+gameplay+9+16+no+copyright+60fps',
    ),
    (
      title: 'Pixabay — Free Vertical Gaming Loops',
      subtitle: 'Royalty-free HD vertical gaming backgrounds',
      url: 'https://pixabay.com/videos/search/minecraft%20parkour/',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _loadClips();
  }

  @override
  void didUpdateWidget(covariant ParkourScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.backendUrl != widget.backendUrl) {
      _loadClips();
    }
  }

  @override
  void dispose() {
    _parkourUrlController.dispose();
    super.dispose();
  }

  Future<void> _loadClips() async {
    try {
      final api = ReelStoryApiClient(baseUrl: widget.backendUrl);
      final clips = await api.listParkourClips();
      if (!mounted) return;
      setState(() {
        _clips = clips;
        _loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e.toString());
    }
  }

  Future<void> _importFromUrl() async {
    final url = _parkourUrlController.text.trim();
    if (!url.startsWith('http')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Paste a valid YouTube, TikTok, or direct MP4 URL.'),
        ),
      );
      return;
    }

    setState(() => _downloading = true);
    try {
      final api = ReelStoryApiClient(baseUrl: widget.backendUrl);
      final clip = await api.downloadParkourFromUrl(url: url);
      if (!mounted) return;
      _parkourUrlController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Imported ${clip.filename}')),
      );
      await _loadClips();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Import failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _uploadLocalMp4() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['mp4'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return;
    final file = picked.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not read bytes from that MP4.')),
      );
      return;
    }

    setState(() => _uploading = true);
    try {
      final api = ReelStoryApiClient(baseUrl: widget.backendUrl);
      final uploaded = await api.uploadParkourBytes(
        filename: file.name,
        bytes: bytes,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Uploaded ${uploaded.filename}')),
      );
      await _loadClips();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Upload failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _generateStarter() async {
    setState(() => _generatingStarter = true);
    try {
      final api = ReelStoryApiClient(baseUrl: widget.backendUrl);
      final clip = await api.generateStarterParkour();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Created starter clip: ${clip.filename}')),
      );
      await _loadClips();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not generate starter clip: $e')),
      );
    } finally {
      if (mounted) setState(() => _generatingStarter = false);
    }
  }

  Future<void> _deleteClip(String filename) async {
    try {
      final api = ReelStoryApiClient(baseUrl: widget.backendUrl);
      await api.deleteParkourClip(filename);
      await _loadClips();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Delete failed: $e')),
      );
    }
  }

  Future<void> _openUrl(String url) async {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _loadClips,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const StudioHeroBanner(
            badgeText: '9:16 BACKGROUND LIBRARY',
            title: 'Minecraft Parkour Clips',
            subtitle:
                'Import any YouTube, TikTok, or direct MP4 parkour link (auto-cropped to 1080×1920), upload from your device, or browse free libraries below.',
            icon: Icons.landscape_rounded,
          ),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Import from Link or File',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: StudioTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _parkourUrlController,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'YouTube, TikTok, or direct .mp4 URL',
                      hintText: 'https://www.youtube.com/watch?v=...',
                      prefixIcon: Icon(Icons.cloud_download_outlined),
                    ),
                  ),
                  const SizedBox(height: 14),
                  StudioGradientButton(
                    onPressed: _downloading ? null : _importFromUrl,
                    loading: _downloading,
                    icon: Icons.download_rounded,
                    label: _downloading
                        ? 'Downloading & Cropping to 9:16...'
                        : 'Import URL to Parkour Library',
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _uploading ? null : _uploadLocalMp4,
                        icon: _uploading
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.upload_file_rounded),
                        label: const Text('Upload Local MP4'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _generatingStarter ? null : _generateStarter,
                        icon: _generatingStarter
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.auto_fix_high_rounded),
                        label: const Text('Create Starter Loop'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Free 9:16 Parkour Sources',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: StudioTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Open any library, copy a video link, and paste it above.',
                    style: TextStyle(
                      color: StudioTheme.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ..._sources.map(
                    (src) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: InkWell(
                        onTap: () => _openUrl(src.url),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: StudioTheme.bgSurfaceElevated,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: StudioTheme.borderSubtle),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.open_in_new_rounded,
                                color: StudioTheme.accentCyan,
                                size: 20,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      src.title,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: StudioTheme.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      src.subtitle,
                                      style: const TextStyle(
                                        color: StudioTheme.textSecondary,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Installed Clips (${_clips.length})',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: StudioTheme.textPrimary,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Refresh list',
                        onPressed: _loadClips,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_loadError != null && _clips.isEmpty)
                    const Text(
                      'Engine not connected yet. Open Settings to connect or start the local engine.',
                      style: TextStyle(color: StudioTheme.textSecondary),
                    )
                  else if (_clips.isEmpty)
                    const Text(
                      'No parkour clips saved yet. ReelStory will auto-generate a starter background on your first render, or import a Minecraft clip above.',
                      style: TextStyle(color: StudioTheme.textSecondary),
                    )
                  else
                    ..._clips.map(
                      (clip) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: StudioTheme.bgSurfaceElevated,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: StudioTheme.borderSubtle),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.video_file_rounded,
                              color: StudioTheme.accentEmerald,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    clip.filename,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: StudioTheme.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${(clip.sizeBytes / (1024 * 1024)).toStringAsFixed(2)} MB',
                                    style: const TextStyle(
                                      color: StudioTheme.textSecondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Delete clip',
                              onPressed: () => _deleteClip(clip.filename),
                              icon: const Icon(
                                Icons.delete_outline,
                                color: StudioTheme.dangerCoral,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

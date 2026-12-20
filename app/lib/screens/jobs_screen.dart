import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../models/models.dart';
import '../services/api_client.dart';
import '../services/job_monitor_service.dart';
import '../theme/studio_theme.dart';

class JobsScreen extends StatefulWidget {
  const JobsScreen({
    super.key,
    required this.backendUrl,
    required this.jobMonitor,
    required this.onOpenSettings,
  });

  final String backendUrl;
  final JobMonitorService jobMonitor;
  final VoidCallback onOpenSettings;

  @override
  State<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends State<JobsScreen> {
  @override
  void initState() {
    super.initState();
    widget.jobMonitor.addListener(_onUpdate);
  }

  @override
  void dispose() {
    widget.jobMonitor.removeListener(_onUpdate);
    super.dispose();
  }

  void _onUpdate() {
    if (mounted) setState(() {});
  }

  Future<void> _deleteJob(String jobId) async {
    try {
      final api = ReelStoryApiClient(baseUrl: widget.backendUrl);
      await api.deleteJob(jobId);
      await widget.jobMonitor.refreshNow();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Delete failed: $e')),
      );
    }
  }

  Future<void> _openVideoUrl(String fullUrl) async {
    final uri = Uri.parse(fullUrl);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open $fullUrl')),
      );
    }
  }

  Future<void> _shareVideoUrl(JobItem job, String fullUrl) async {
    await Share.share(
      'Watch my ReelStory Studio video "${job.title ?? job.jobId}": $fullUrl',
      subject: job.title ?? 'ReelStory Studio Video',
    );
  }

  void _openPreviewModal(JobItem job, String fullUrl) {
    showDialog<void>(
      context: context,
      builder: (_) => _VideoPreviewDialog(
        title: job.title ?? job.jobId,
        videoUrl: fullUrl,
        onDownload: () => _openVideoUrl(fullUrl),
        onShare: () => _shareVideoUrl(job, fullUrl),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final api = ReelStoryApiClient(baseUrl: widget.backendUrl);
    final jobs = widget.jobMonitor.jobs;
    final error = widget.jobMonitor.lastError;

    if (widget.jobMonitor.loading && jobs.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: widget.jobMonitor.refreshNow,
      child: jobs.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const StudioHeroBanner(
                  badgeText: 'BACKGROUND RENDER QUEUE',
                  title: 'Render Jobs',
                  subtitle:
                      'Jobs run in the background — you can switch tabs or minimize the app and you will receive a notification the moment your video is ready.',
                  icon: Icons.movie_filter_rounded,
                ),
                const SizedBox(height: 36),
                Icon(
                  error != null
                      ? Icons.cloud_off_rounded
                      : Icons.video_library_outlined,
                  size: 64,
                  color: StudioTheme.textSecondary,
                ),
                const SizedBox(height: 16),
                Text(
                  error != null ? 'Engine Not Connected' : 'No Render Jobs Yet',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: StudioTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  error != null
                      ? 'Open Settings to start the built-in PC engine or scan Wi-Fi from your phone.'
                      : 'Paste a short video link in Continue or paste an AI script in Create to start rendering.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: StudioTheme.textSecondary,
                    height: 1.4,
                  ),
                ),
                if (error != null) ...[
                  const SizedBox(height: 20),
                  Center(
                    child: FilledButton.icon(
                      onPressed: widget.onOpenSettings,
                      icon: const Icon(Icons.settings_rounded),
                      label: const Text('Open Engine Settings'),
                    ),
                  ),
                ],
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.all(20),
              itemCount: jobs.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return const Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: StudioHeroBanner(
                      badgeText: 'BACKGROUND RENDER QUEUE',
                      title: 'Render Jobs',
                      subtitle:
                          'Runs automatically in the background and notifies you when each 9:16 video finishes.',
                      icon: Icons.movie_filter_rounded,
                    ),
                  );
                }

                final job = jobs[index - 1];
                final fullVideoUrl = job.outputVideoUrl != null
                    ? api.resolveOutputUrl(job.outputVideoUrl!)
                    : null;

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              job.mode == 'continue_reel'
                                  ? Icons.smart_display_outlined
                                  : Icons.chat_bubble_outline,
                              color: StudioTheme.accentCyan,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                job.title ?? job.jobId,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: StudioTheme.textPrimary,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: job.isCompleted
                                    ? const Color(0xFF0E3A2D)
                                    : job.isFailed
                                        ? const Color(0xFF3E1625)
                                        : const Color(0xFF1A2850),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: job.isCompleted
                                      ? StudioTheme.accentEmerald
                                      : job.isFailed
                                          ? StudioTheme.dangerCoral
                                          : StudioTheme.accentCyan,
                                ),
                              ),
                              child: Text(
                                job.status.toUpperCase(),
                                style: TextStyle(
                                  color: job.isCompleted
                                      ? StudioTheme.accentEmerald
                                      : job.isFailed
                                          ? StudioTheme.dangerCoral
                                          : StudioTheme.accentCyan,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Delete job',
                              onPressed: () => _deleteJob(job.jobId),
                              icon: const Icon(Icons.delete_outline, size: 20),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${job.stage} • ${job.theme} • ${job.progress}%',
                          style: const TextStyle(
                            color: StudioTheme.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            minHeight: 7,
                            value: job.isFailed ? 1.0 : job.progress / 100.0,
                            color: job.isFailed
                                ? StudioTheme.dangerCoral
                                : (job.isCompleted
                                    ? StudioTheme.accentEmerald
                                    : StudioTheme.accentCyan),
                          ),
                        ),
                        if (job.error != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            job.error!,
                            style: const TextStyle(
                              color: StudioTheme.dangerCoral,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                        if (job.isCompleted && fullVideoUrl != null) ...[
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilledButton.icon(
                                onPressed: () =>
                                    _openPreviewModal(job, fullVideoUrl),
                                icon: const Icon(Icons.play_arrow_rounded),
                                label: const Text('Preview 9:16'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _openVideoUrl(fullVideoUrl),
                                icon: const Icon(Icons.download_rounded),
                                label: const Text('Download'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () =>
                                    _shareVideoUrl(job, fullVideoUrl),
                                icon: const Icon(Icons.share_rounded),
                                label: const Text('Share'),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _VideoPreviewDialog extends StatefulWidget {
  const _VideoPreviewDialog({
    required this.title,
    required this.videoUrl,
    required this.onDownload,
    required this.onShare,
  });

  final String title;
  final String videoUrl;
  final VoidCallback onDownload;
  final VoidCallback onShare;

  @override
  State<_VideoPreviewDialog> createState() => _VideoPreviewDialogState();
}

class _VideoPreviewDialogState extends State<_VideoPreviewDialog> {
  VideoPlayerController? _controller;
  bool _ready = false;
  String? _initError;

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    try {
      final ctrl =
          VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl));
      await ctrl.initialize();
      await ctrl.setLooping(true);
      await ctrl.play();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() {
        _controller = ctrl;
        _ready = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _initError = e.toString());
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: Theme.of(context).textTheme.titleMedium,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: AspectRatio(
                  aspectRatio: 9 / 16,
                  child: Container(
                    color: Colors.black,
                    child: _ready && _controller != null
                        ? GestureDetector(
                            onTap: () {
                              setState(() {
                                if (_controller!.value.isPlaying) {
                                  _controller!.pause();
                                } else {
                                  _controller!.play();
                                }
                              });
                            },
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                VideoPlayer(_controller!),
                                if (!_controller!.value.isPlaying)
                                  const CircleAvatar(
                                    radius: 28,
                                    backgroundColor: Colors.black54,
                                    child: Icon(
                                      Icons.play_arrow,
                                      size: 36,
                                      color: Colors.white,
                                    ),
                                  ),
                              ],
                            ),
                          )
                        : _initError != null
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(20),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.ondemand_video,
                                        color: Colors.white70,
                                        size: 48,
                                      ),
                                      const SizedBox(height: 12),
                                      const Text(
                                        'Inline preview is unavailable on this OS. Click below to open in your system player.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(color: Colors.white),
                                      ),
                                      const SizedBox(height: 12),
                                      FilledButton.icon(
                                        onPressed: widget.onDownload,
                                        icon: const Icon(Icons.open_in_new),
                                        label: const Text('Open in Player'),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : const Center(child: CircularProgressIndicator()),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    onPressed: widget.onDownload,
                    icon: const Icon(Icons.download),
                    label: const Text('Download'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: widget.onShare,
                    icon: const Icon(Icons.share),
                    label: const Text('Share'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

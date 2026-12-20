import 'dart:async';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../models/models.dart';
import '../services/api_client.dart';
import '../theme/studio_theme.dart';

class JobsScreen extends StatefulWidget {
  const JobsScreen({
    super.key,
    required this.backendUrl,
    this.isActive = true,
  });

  final String backendUrl;
  final bool isActive;

  @override
  State<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends State<JobsScreen> {
  List<JobItem> _jobs = [];
  bool _loading = false;
  String? _error;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    if (widget.isActive) {
      _startPolling();
    }
  }

  @override
  void didUpdateWidget(covariant JobsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _startPolling();
    } else if (!widget.isActive && oldWidget.isActive) {
      _stopPolling();
    } else if (widget.isActive && oldWidget.backendUrl != widget.backendUrl) {
      _fetchJobs();
    }
  }

  void _startPolling() {
    _stopPolling();
    if (_jobs.isEmpty) {
      _loading = true;
    }
    _fetchJobs();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) => _fetchJobs());
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  @override
  void dispose() {
    _stopPolling();
    super.dispose();
  }

  Future<void> _fetchJobs() async {
    try {
      final api = ReelStoryApiClient(baseUrl: widget.backendUrl);
      final list = await api.listJobs();
      if (!mounted) return;
      setState(() {
        _jobs = list;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _deleteJob(String jobId) async {
    try {
      final api = ReelStoryApiClient(baseUrl: widget.backendUrl);
      await api.deleteJob(jobId);
      await _fetchJobs();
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

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: _fetchJobs,
      child: _jobs.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const SizedBox(height: 60),
                const Icon(Icons.video_library_outlined, size: 64),
                const SizedBox(height: 16),
                Text(
                  _error != null
                      ? 'Unable to reach backend'
                      : 'No render jobs yet',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  _error ??
                      'Create a story or continue an Instagram Reel to see live render progress here.',
                  textAlign: TextAlign.center,
                ),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _jobs.length,
              itemBuilder: (context, index) {
                final job = _jobs[index];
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
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                job.title ?? job.jobId,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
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
                        const SizedBox(height: 6),
                        Text(
                          '${job.stage} • ${job.theme} • ${job.progress}%',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: job.isFailed ? 1.0 : job.progress / 100.0,
                          color: job.isFailed
                              ? Theme.of(context).colorScheme.error
                              : null,
                        ),
                        if (job.error != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            job.error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                              fontSize: 12,
                            ),
                          ),
                        ],
                        if (job.isCompleted && fullVideoUrl != null) ...[
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilledButton.icon(
                                onPressed: () =>
                                    _openPreviewModal(job, fullVideoUrl),
                                icon: const Icon(Icons.play_arrow),
                                label: const Text('Preview 9:16'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _openVideoUrl(fullVideoUrl),
                                icon: const Icon(Icons.download),
                                label: const Text('Download'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () =>
                                    _shareVideoUrl(job, fullVideoUrl),
                                icon: const Icon(Icons.share),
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
                                        'Inline video preview is unavailable on this platform.',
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

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_client.dart';
import '../services/share_receiver_service.dart';

class ContinueReelScreen extends StatefulWidget {
  const ContinueReelScreen({
    super.key,
    required this.backendUrl,
    required this.onJobCreated,
    this.sharedReelUrl,
    this.autoStartDefault = true,
  });

  final String backendUrl;
  final String? sharedReelUrl;
  final VoidCallback onJobCreated;
  final bool autoStartDefault;

  @override
  State<ContinueReelScreen> createState() => _ContinueReelScreenState();
}

class _ContinueReelScreenState extends State<ContinueReelScreen> {
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _instructionsController = TextEditingController();

  String _theme = 'imessage';
  String _tone = 'dramatic';
  String _ttsProvider = 'elevenlabs_clone';
  bool _stitchOriginalReel = true;
  late bool _autoStartOnLink;
  int _messageCount = 8;
  bool _submitting = false;
  VideoPlatform? _detectedPlatform;
  String? _lastAutoSubmittedUrl;

  static const List<String> _tones = [
    'dramatic',
    'funny',
    'horror',
    'plot_twist',
    'chaotic',
  ];

  @override
  void initState() {
    super.initState();
    _autoStartOnLink = widget.autoStartDefault;
    if (widget.sharedReelUrl != null && widget.sharedReelUrl!.isNotEmpty) {
      _applyIncomingUrl(widget.sharedReelUrl!, triggerAutoStart: _autoStartOnLink);
    }
  }

  @override
  void didUpdateWidget(covariant ContinueReelScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.sharedReelUrl != null &&
        widget.sharedReelUrl!.isNotEmpty &&
        widget.sharedReelUrl != oldWidget.sharedReelUrl) {
      _applyIncomingUrl(widget.sharedReelUrl!, triggerAutoStart: _autoStartOnLink);
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _instructionsController.dispose();
    super.dispose();
  }

  void _applyIncomingUrl(String raw, {required bool triggerAutoStart}) {
    final cleaned = ShareReceiverService.extractUrl(raw) ?? raw.trim();
    final detected = ShareReceiverService.detectPlatform(cleaned);
    _urlController.text = cleaned;
    setState(() => _detectedPlatform = detected);

    if (triggerAutoStart &&
        detected != null &&
        cleaned != _lastAutoSubmittedUrl &&
        !_submitting) {
      _lastAutoSubmittedUrl = cleaned;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_submitting) {
          _submit();
        }
      });
    }
  }

  void _onUrlChanged(String value) {
    final detected = ShareReceiverService.detectPlatform(value);
    if (detected != _detectedPlatform) {
      setState(() => _detectedPlatform = detected);
    }

    // Detect pasted full short-video URLs (Instagram, TikTok, YouTube Shorts)
    // and kick off automatically without asking.
    final extracted = ShareReceiverService.extractUrl(value);
    if (_autoStartOnLink &&
        extracted != null &&
        detected != null &&
        detected != VideoPlatform.generic &&
        extracted != _lastAutoSubmittedUrl &&
        !_submitting) {
      _lastAutoSubmittedUrl = extracted;
      _urlController.text = extracted;
      _urlController.selection = TextSelection.collapsed(
        offset: extracted.length,
      );
      _submit();
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null && data!.text!.trim().isNotEmpty) {
      _applyIncomingUrl(data.text!, triggerAutoStart: _autoStartOnLink);
    }
  }

  Future<void> _submit() async {
    final raw = _urlController.text.trim();
    final url = ShareReceiverService.extractUrl(raw);
    if (url == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Paste or share a valid Instagram Reel, TikTok, or YouTube Shorts link.',
          ),
        ),
      );
      return;
    }

    final platform = ShareReceiverService.detectPlatform(url);
    setState(() {
      _submitting = true;
      _detectedPlatform = platform;
    });
    try {
      final api = ReelStoryApiClient(baseUrl: widget.backendUrl);
      await api.submitContinueReel(
        reelUrl: url,
        theme: _theme,
        tone: _tone,
        stitchOriginalReel: _stitchOriginalReel,
        ttsProvider: _ttsProvider,
        extraInstructions: _instructionsController.text,
        messageCount: _messageCount,
      );
      if (!mounted) return;
      final label = platform?.displayName ?? 'Video';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$label detected — continuation job started!')),
      );
      widget.onJobCreated();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to submit job: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  IconData _platformIcon(VideoPlatform platform) {
    switch (platform) {
      case VideoPlatform.instagram:
        return Icons.camera_alt_outlined;
      case VideoPlatform.tiktok:
        return Icons.music_note;
      case VideoPlatform.youtubeShorts:
        return Icons.play_circle_outline;
      case VideoPlatform.generic:
        return Icons.link;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Continue Any Short Video',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 6),
        Text(
          'Paste or share an Instagram Reel, TikTok, or YouTube Short link. '
          'ReelStory auto-detects the platform, clones speaker voices, and renders your 9:16 chat continuation automatically.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _urlController,
          keyboardType: TextInputType.url,
          onChanged: _onUrlChanged,
          decoration: InputDecoration(
            labelText: 'Instagram Reel, TikTok, or YouTube Short URL',
            hintText: 'Just paste or share any link...',
            border: const OutlineInputBorder(),
            prefixIcon: const Icon(Icons.link),
            suffixIcon: IconButton(
              tooltip: 'Paste URL',
              onPressed: _pasteFromClipboard,
              icon: const Icon(Icons.content_paste),
            ),
          ),
        ),
        if (_detectedPlatform != null) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Chip(
              avatar: Icon(_platformIcon(_detectedPlatform!), size: 18),
              label: Text('Detected: ${_detectedPlatform!.displayName}'),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              SwitchListTile(
                title: const Text('Auto-Start on Paste / Share'),
                subtitle: const Text(
                  'Immediately detects the platform and generates the video with zero extra clicks.',
                ),
                value: _autoStartOnLink,
                onChanged: (v) => setState(() => _autoStartOnLink = v),
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text('Stitch Original Video Before Continuation'),
                subtitle: const Text(
                  'Prepends the original Reel / TikTok / Short seamlessly before the chat starts.',
                ),
                value: _stitchOriginalReel,
                onChanged: (v) => setState(() => _stitchOriginalReel = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text('Chat Theme', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'imessage', label: Text('iMessage')),
            ButtonSegment(value: 'whatsapp', label: Text('WhatsApp')),
            ButtonSegment(value: 'instagram_dm', label: Text('Insta DM')),
          ],
          selected: {_theme},
          onSelectionChanged: (sel) => setState(() => _theme = sel.first),
        ),
        const SizedBox(height: 18),
        Text('Continuation Tone', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _tones.map((tone) {
            final selected = _tone == tone;
            return ChoiceChip(
              label: Text(tone.replaceAll('_', ' ').toUpperCase()),
              selected: selected,
              onSelected: (_) => setState(() => _tone = tone),
            );
          }).toList(),
        ),
        const SizedBox(height: 18),
        DropdownButtonFormField<String>(
          value: _ttsProvider,
          decoration: const InputDecoration(
            labelText: 'Voice Synthesis / Cloning Mode',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.record_voice_over),
          ),
          items: const [
            DropdownMenuItem(
              value: 'elevenlabs_clone',
              child: Text('ElevenLabs Clone (Cloud Voice Cloning)'),
            ),
            DropdownMenuItem(
              value: 'edge_free',
              child: Text('Edge Free Neural Voices (CPU, No Key)'),
            ),
            DropdownMenuItem(
              value: 'gemini_tts',
              child: Text('Gemini 3.8 Flash TTS (Expressive)'),
            ),
            DropdownMenuItem(
              value: 'qwen3_local',
              child: Text('Qwen3 Local Clone (GPU Host Only)'),
            ),
            DropdownMenuItem(
              value: 'mock_ci',
              child: Text('Mock CI Audio (Offline Test)'),
            ),
          ],
          onChanged: (v) {
            if (v != null) setState(() => _ttsProvider = v);
          },
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Text(
              'Continuation Messages: $_messageCount',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Expanded(
              child: Slider(
                min: 4,
                max: 16,
                divisions: 12,
                value: _messageCount.toDouble(),
                label: '$_messageCount',
                onChanged: (v) => setState(() => _messageCount = v.round()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _instructionsController,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Optional Twist / Extra Direction',
            hintText: 'e.g. Reveal that the roommate was hiding in the attic all along...',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 22),
        FilledButton.icon(
          onPressed: _submitting ? null : _submit,
          icon: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.movie_creation_outlined),
          label: Text(
            _submitting ? 'Starting Job...' : 'Generate Video Continuation',
          ),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
          ),
        ),
      ],
    );
  }
}

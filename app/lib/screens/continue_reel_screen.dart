import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_client.dart';
import '../services/share_receiver_service.dart';
import '../theme/studio_theme.dart';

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
  final TextEditingController _customCountController = TextEditingController();

  String _theme = 'imessage';
  String _tone = 'dramatic';
  String _ttsProvider = 'edge_free';
  bool _stitchOriginalReel = true;
  bool _unlimitedLength = true;
  late bool _autoStartOnLink;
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
      _applyIncomingUrl(
        widget.sharedReelUrl!,
        triggerAutoStart: _autoStartOnLink,
      );
    }
  }

  @override
  void didUpdateWidget(covariant ContinueReelScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.sharedReelUrl != null &&
        widget.sharedReelUrl!.isNotEmpty &&
        widget.sharedReelUrl != oldWidget.sharedReelUrl) {
      _applyIncomingUrl(
        widget.sharedReelUrl!,
        triggerAutoStart: _autoStartOnLink,
      );
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _instructionsController.dispose();
    _customCountController.dispose();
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

    int? count;
    if (!_unlimitedLength) {
      count = int.tryParse(_customCountController.text.trim());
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
        messageCount: count,
      );
      if (!mounted) return;
      final label = platform?.displayName ?? 'Video';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$label detected — rendering in background! You will be notified when done.',
          ),
        ),
      );
      widget.onJobCreated();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not start render: $e')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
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

  List<Color> _platformColors(VideoPlatform platform) {
    switch (platform) {
      case VideoPlatform.instagram:
        return const [Color(0xFFDD2A7B), Color(0xFFF58529)];
      case VideoPlatform.tiktok:
        return const [Color(0xFF00D9D5), Color(0xFFFF2E63)];
      case VideoPlatform.youtubeShorts:
        return const [Color(0xFFFF2A2A), Color(0xFFC4002F)];
      case VideoPlatform.generic:
        return const [StudioTheme.primaryViolet, StudioTheme.accentCyan];
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const StudioHeroBanner(
          badgeText: 'INSTAGRAM REELS • TIKTOK • YOUTUBE SHORTS',
          title: 'Continue Any Short Video',
          subtitle:
              'Just paste or share any link — ReelStory auto-detects the platform and renders your unlimited-length 9:16 chat continuation in the background.',
          icon: Icons.smart_display_rounded,
        ),
        const SizedBox(height: 18),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _urlController,
                  keyboardType: TextInputType.url,
                  onChanged: _onUrlChanged,
                  decoration: InputDecoration(
                    labelText: 'Reel, TikTok, or YouTube Short URL',
                    hintText: 'Just paste or share any link...',
                    prefixIcon: const Icon(Icons.link_rounded),
                    suffixIcon: IconButton(
                      tooltip: 'Paste URL',
                      onPressed: _pasteFromClipboard,
                      icon: const Icon(Icons.content_paste_rounded),
                    ),
                  ),
                ),
                if (_detectedPlatform != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: _platformColors(_detectedPlatform!),
                      ),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _platformIcon(_detectedPlatform!),
                          size: 16,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Detected: ${_detectedPlatform!.displayName}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Auto-Start on Paste / Share',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Detects the platform and starts immediately without asking.',
                  ),
                  value: _autoStartOnLink,
                  onChanged: (v) => setState(() => _autoStartOnLink = v),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Stitch Original Video First',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Plays the original clip right before the chat continuation.',
                  ),
                  value: _stitchOriginalReel,
                  onChanged: (v) => setState(() => _stitchOriginalReel = v),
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
                  'Style, Length & Voices',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: StudioTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'imessage', label: Text('iMessage')),
                      ButtonSegment(value: 'whatsapp', label: Text('WhatsApp')),
                      ButtonSegment(
                        value: 'instagram_dm',
                        label: Text('Insta DM'),
                      ),
                    ],
                    selected: {_theme},
                    onSelectionChanged: (sel) =>
                        setState(() => _theme = sel.first),
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _tones.map((tone) {
                    return ChoiceChip(
                      label: Text(tone.replaceAll('_', ' ').toUpperCase()),
                      selected: _tone == tone,
                      onSelected: (_) => setState(() => _tone = tone),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: _ttsProvider,
                  decoration: const InputDecoration(
                    labelText: 'Voice Engine',
                    prefixIcon: Icon(Icons.record_voice_over_rounded),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'edge_free',
                      child: Text('Edge Free Neural Voices (Free, No Key)'),
                    ),
                    DropdownMenuItem(
                      value: 'elevenlabs_clone',
                      child: Text('ElevenLabs Clone (Needs API Key)'),
                    ),
                    DropdownMenuItem(
                      value: 'gemini_tts',
                      child: Text('Gemini 3.8 Flash TTS'),
                    ),
                    DropdownMenuItem(
                      value: 'qwen3_local',
                      child: Text('Qwen3 Local (GPU Only)'),
                    ),
                    DropdownMenuItem(
                      value: 'mock_ci',
                      child: Text('Mock Test Audio'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _ttsProvider = v);
                  },
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Unlimited / Auto Length',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'No message limit — AI writes the full continuation.',
                  ),
                  value: _unlimitedLength,
                  onChanged: (v) => setState(() => _unlimitedLength = v),
                ),
                if (!_unlimitedLength) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _customCountController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Target Number of Messages',
                      hintText: 'e.g. 20, 40...',
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _instructionsController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Optional Twist / Direction',
                    hintText:
                        'e.g. Reveal that the roommate was hiding in the attic...',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        StudioGradientButton(
          onPressed: _submitting ? null : _submit,
          loading: _submitting,
          icon: Icons.movie_creation_rounded,
          label:
              _submitting ? 'Starting Job...' : 'Generate Video Continuation',
        ),
      ],
    );
  }
}

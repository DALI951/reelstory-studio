import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_client.dart';

class ContinueReelScreen extends StatefulWidget {
  const ContinueReelScreen({
    super.key,
    required this.backendUrl,
    required this.onJobCreated,
    this.sharedReelUrl,
  });

  final String backendUrl;
  final String? sharedReelUrl;
  final VoidCallback onJobCreated;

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
  int _messageCount = 8;
  bool _submitting = false;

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
    if (widget.sharedReelUrl != null && widget.sharedReelUrl!.isNotEmpty) {
      _urlController.text = widget.sharedReelUrl!;
    }
  }

  @override
  void didUpdateWidget(covariant ContinueReelScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.sharedReelUrl != null &&
        widget.sharedReelUrl!.isNotEmpty &&
        widget.sharedReelUrl != oldWidget.sharedReelUrl) {
      _urlController.text = widget.sharedReelUrl!;
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _instructionsController.dispose();
    super.dispose();
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null && data!.text!.trim().isNotEmpty) {
      setState(() => _urlController.text = data.text!.trim());
    }
  }

  Future<void> _submit() async {
    final url = _urlController.text.trim();
    if (url.isEmpty || !url.startsWith('http')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter or share a valid Instagram Reel URL.'),
        ),
      );
      return;
    }

    setState(() => _submitting = true);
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reel continuation job queued!')),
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

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Continue an Instagram Reel',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 6),
        Text(
          'Share a Reel directly from Instagram on Android or paste a link below. '
          'Gemini watches the clip, extracts speaker voices, and renders a 9:16 chat continuation.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _urlController,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            labelText: 'Instagram Reel URL',
            hintText: 'https://www.instagram.com/reel/...',
            border: const OutlineInputBorder(),
            prefixIcon: const Icon(Icons.link),
            suffixIcon: IconButton(
              tooltip: 'Paste URL',
              onPressed: _pasteFromClipboard,
              icon: const Icon(Icons.content_paste),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: SwitchListTile(
            title: const Text('Stitch Original Reel Before Continuation'),
            subtitle: const Text(
              'Prepends the original Reel clip seamlessly before the chat messages start.',
            ),
            value: _stitchOriginalReel,
            onChanged: (v) => setState(() => _stitchOriginalReel = v),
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
            _submitting ? 'Submitting Job...' : 'Generate Reel Continuation',
          ),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
          ),
        ),
      ],
    );
  }
}

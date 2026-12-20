import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/api_client.dart';

class CreateStoryScreen extends StatefulWidget {
  const CreateStoryScreen({
    super.key,
    required this.backendUrl,
    required this.onJobCreated,
  });

  final String backendUrl;
  final VoidCallback onJobCreated;

  @override
  State<CreateStoryScreen> createState() => _CreateStoryScreenState();
}

class _CreateStoryScreenState extends State<CreateStoryScreen> {
  final TextEditingController _promptController = TextEditingController();
  final List<CharacterDraft> _characters = [
    CharacterDraft(name: 'Maya', gender: 'female', side: 'left'),
    CharacterDraft(name: 'Alex', gender: 'male', side: 'right'),
  ];

  String _theme = 'imessage';
  String _tone = 'dramatic';
  String _ttsProvider = 'edge_free';
  int _messageCount = 8;
  bool _submitting = false;

  static const List<String> _tones = [
    'dramatic',
    'funny',
    'horror',
    'romance',
    'unhinged',
  ];

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  void _addCharacter() {
    if (_characters.length >= 6) return;
    setState(() {
      final idx = _characters.length + 1;
      _characters.add(
        CharacterDraft(
          name: 'Person $idx',
          gender: idx.isEven ? 'male' : 'female',
          side: idx.isEven ? 'right' : 'left',
        ),
      );
    });
  }

  void _removeCharacter(int index) {
    if (_characters.length <= 1) return;
    setState(() => _characters.removeAt(index));
  }

  Future<void> _submit() async {
    final prompt = _promptController.text.trim();
    if (prompt.length < 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Write a story prompt (at least 5 characters).'),
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final api = ReelStoryApiClient(baseUrl: widget.backendUrl);
      await api.submitCreateStory(
        prompt: prompt,
        characters: _characters,
        theme: _theme,
        tone: _tone,
        ttsProvider: _ttsProvider,
        messageCount: _messageCount,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Story video job queued!')),
      );
      widget.onJobCreated();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to submit story: $e')),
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
          'Create Story from Prompt',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 6),
        Text(
          'Describe a plot hook, set up your cast, pick a chat style and tone, '
          'and render an audio-synced 9:16 parkour chat video.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _promptController,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Story Prompt',
            hintText:
                'My Uber driver locked the doors and started reading my private messages out loud...',
            border: OutlineInputBorder(),
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Characters (${_characters.length})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            TextButton.icon(
              onPressed: _characters.length < 6 ? _addCharacter : null,
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Add Character'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ...List.generate(_characters.length, (idx) {
          final character = _characters[idx];
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          initialValue: character.name,
                          decoration: InputDecoration(
                            labelText: 'Character ${idx + 1} Name',
                            isDense: true,
                            border: const OutlineInputBorder(),
                          ),
                          onChanged: (v) => character.name = v,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_characters.length > 1)
                        IconButton(
                          tooltip: 'Remove character',
                          onPressed: () => _removeCharacter(idx),
                          icon: const Icon(Icons.delete_outline),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: character.gender,
                          decoration: const InputDecoration(
                            labelText: 'Voice Gender',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'female', child: Text('Female')),
                            DropdownMenuItem(value: 'male', child: Text('Male')),
                            DropdownMenuItem(value: 'neutral', child: Text('Neutral')),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => character.gender = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: character.side,
                          decoration: const InputDecoration(
                            labelText: 'Chat Side',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'left', child: Text('Left (Incoming)')),
                            DropdownMenuItem(value: 'right', child: Text('Right (POV)')),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => character.side = v);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 12),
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
        const SizedBox(height: 16),
        Text('Story Tone', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _tones.map((tone) {
            return ChoiceChip(
              label: Text(tone.toUpperCase()),
              selected: _tone == tone,
              onSelected: (_) => setState(() => _tone = tone),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          value: _ttsProvider,
          decoration: const InputDecoration(
            labelText: 'TTS Voice Engine',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.graphic_eq),
          ),
          items: const [
            DropdownMenuItem(
              value: 'edge_free',
              child: Text('Edge Free Neural Voices (Default CPU)'),
            ),
            DropdownMenuItem(
              value: 'gemini_tts',
              child: Text('Gemini 3.8 Flash TTS (Expressive)'),
            ),
            DropdownMenuItem(
              value: 'elevenlabs_clone',
              child: Text('ElevenLabs Voices'),
            ),
            DropdownMenuItem(
              value: 'qwen3_local',
              child: Text('Qwen3 Local (GPU Host Only)'),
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
        const SizedBox(height: 12),
        Row(
          children: [
            Text(
              'Messages: $_messageCount',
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
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: _submitting ? null : _submit,
          icon: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.auto_awesome),
          label: Text(_submitting ? 'Creating Story...' : 'Render Chat Story Video'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
          ),
        ),
      ],
    );
  }
}

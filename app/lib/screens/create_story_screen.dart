import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';
import '../services/api_client.dart';
import '../theme/studio_theme.dart';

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
  final TextEditingController _customScriptController = TextEditingController();
  final TextEditingController _customCountController = TextEditingController();

  final List<CharacterDraft> _characters = [
    CharacterDraft(name: 'Maya', gender: 'female', side: 'left'),
    CharacterDraft(name: 'Alex', gender: 'male', side: 'right'),
  ];

  // 'script' = Copy Master AI Prompt + Paste Unlimited Script (works free with NO API key!)
  // 'ai'     = Built-in Gemini AI writes directly from prompt
  String _mode = 'script';
  String _theme = 'imessage';
  String _tone = 'dramatic';
  String _ttsProvider = 'edge_free';
  bool _unlimitedLength = true;
  bool _showPromptPreview = false;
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
    _customScriptController.dispose();
    _customCountController.dispose();
    super.dispose();
  }

  void _addCharacter() {
    if (_characters.length >= 12) return;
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

  String _currentMasterPrompt() {
    return ReelStoryApiClient.buildMasterAiPrompt(
      topic: _promptController.text,
      tone: _tone,
      characters: _characters,
    );
  }

  Future<void> _copyMasterPrompt() async {
    final prompt = _currentMasterPrompt();
    await Clipboard.setData(ClipboardData(text: prompt));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'AI Prompt copied! Paste it into ChatGPT, Gemini, or Claude, then paste the reply below.',
        ),
      ),
    );
  }

  Future<void> _pasteScriptFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null && data!.text!.trim().isNotEmpty) {
      setState(() => _customScriptController.text = data.text!.trim());
    }
  }

  Future<void> _submit() async {
    final api = ReelStoryApiClient(baseUrl: widget.backendUrl);

    if (_mode == 'script') {
      final rawScript = _customScriptController.text.trim();
      if (rawScript.length < 5) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Paste the AI JSON or `Name: message` dialogue script first.',
            ),
          ),
        );
        return;
      }

      setState(() => _submitting = true);
      try {
        await api.submitCreateFromScript(
          rawScript: rawScript,
          characters: _characters,
          theme: _theme,
          ttsProvider: _ttsProvider,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Rendering in background! You will get a notification when it finishes.',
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
      return;
    }

    // Built-in Gemini AI mode
    final prompt = _promptController.text.trim();
    if (prompt.length < 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Write a story idea (at least 5 characters).'),
        ),
      );
      return;
    }

    int? count;
    if (!_unlimitedLength) {
      count = int.tryParse(_customCountController.text.trim());
    }

    setState(() => _submitting = true);
    try {
      await api.submitCreateStory(
        prompt: prompt,
        characters: _characters,
        theme: _theme,
        tone: _tone,
        ttsProvider: _ttsProvider,
        messageCount: count,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Story job started in background! You will be notified when ready.',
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

  @override
  Widget build(BuildContext context) {
    final pastedLineCount = _customScriptController.text
        .split('\n')
        .where((l) => l.trim().isNotEmpty)
        .length;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const StudioHeroBanner(
          badgeText: 'UNLIMITED MESSAGES • FREE AI PROMPT MODE',
          title: 'Create Story from Prompt',
          subtitle:
              'Copy our AI Prompt to use with ChatGPT/Gemini/Claude for free with unlimited messages, or generate directly with your Gemini API key.',
          icon: Icons.auto_awesome_rounded,
        ),
        const SizedBox(height: 16),

        // Mode Switcher
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'script',
                icon: Icon(Icons.content_copy_rounded, size: 18),
                label: Text('Use Any AI / Script'),
              ),
              ButtonSegment(
                value: 'ai',
                icon: Icon(Icons.bolt_rounded, size: 18),
                label: Text('Built-in Gemini AI'),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: (sel) => setState(() => _mode = sel.first),
          ),
        ),
        const SizedBox(height: 16),

        // Story Idea / Prompt Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _promptController,
                  maxLines: 3,
                  onChanged: (_) {
                    if (_showPromptPreview) setState(() {});
                  },
                  decoration: InputDecoration(
                    labelText: _mode == 'script'
                        ? 'Your Story Idea (auto-filled into the AI Prompt)'
                        : 'Story Prompt',
                    hintText:
                        'My Uber driver locked the doors and started reading my private messages out loud...',
                    alignLabelWithHint: true,
                  ),
                ),
                if (_mode == 'script') ...[
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      FilledButton.icon(
                        onPressed: _copyMasterPrompt,
                        icon: const Icon(Icons.copy_all_rounded),
                        label: const Text('Copy AI Prompt'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => setState(
                          () => _showPromptPreview = !_showPromptPreview,
                        ),
                        icon: Icon(
                          _showPromptPreview
                              ? Icons.expand_less
                              : Icons.visibility_outlined,
                        ),
                        label: Text(
                          _showPromptPreview ? 'Hide Prompt' : 'Preview Prompt',
                        ),
                      ),
                    ],
                  ),
                  if (_showPromptPreview) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0A0F1D),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: StudioTheme.borderSubtle),
                      ),
                      child: SelectableText(
                        _currentMasterPrompt(),
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: StudioTheme.textSecondary,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Paste AI Output (JSON or Name: Message)',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: StudioTheme.textPrimary,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _pasteScriptFromClipboard,
                        icon: const Icon(Icons.content_paste_rounded, size: 18),
                        label: const Text('Paste'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _customScriptController,
                    maxLines: 8,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      hintText:
                          'Paste the JSON from ChatGPT/Gemini/Claude here, OR plain lines:\n'
                          'Maya: Wait... did you just hear that?\n'
                          'Alex: I am not even home right now.',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    pastedLineCount > 0
                        ? '$pastedLineCount lines ready • No message limit'
                        : 'Unlimited messages supported — zero Gemini API key required.',
                    style: const TextStyle(
                      color: StudioTheme.accentCyan,
                      fontSize: 12.5,
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Unlimited / Auto Story Length',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'AI writes as many messages as needed without cutting the story short.',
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
                        labelText: 'Target Number of Messages (any number)',
                        hintText: 'e.g. 25, 40, 80...',
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Cast Card
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Characters (${_characters.length})',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: StudioTheme.textPrimary,
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: _characters.length < 12 ? _addCharacter : null,
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: const Text('Add Character'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ...List.generate(_characters.length, (idx) {
          final character = _characters[idx];
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(14),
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
                          ),
                          onChanged: (v) => character.name = v,
                        ),
                      ),
                      if (_characters.length > 1) ...[
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: 'Remove character',
                          onPressed: () => _removeCharacter(idx),
                          icon: const Icon(
                            Icons.delete_outline,
                            color: StudioTheme.dangerCoral,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          value: character.gender,
                          decoration: const InputDecoration(
                            labelText: 'Voice',
                            isDense: true,
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'female',
                              child: Text('Female'),
                            ),
                            DropdownMenuItem(
                              value: 'male',
                              child: Text('Male'),
                            ),
                            DropdownMenuItem(
                              value: 'neutral',
                              child: Text('Neutral'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => character.gender = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          value: character.side,
                          decoration: const InputDecoration(
                            labelText: 'Side',
                            isDense: true,
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'left',
                              child: Text('Left'),
                            ),
                            DropdownMenuItem(
                              value: 'right',
                              child: Text('Right'),
                            ),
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
        const SizedBox(height: 8),

        // Style & Voice Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Chat Style, Tone & Voices',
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
                      label: Text(tone.toUpperCase()),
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
                    prefixIcon: Icon(Icons.graphic_eq_rounded),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'edge_free',
                      child: Text('Edge Free Neural Voices (Free, No Key)'),
                    ),
                    DropdownMenuItem(
                      value: 'gemini_tts',
                      child: Text('Gemini 3.8 Flash TTS'),
                    ),
                    DropdownMenuItem(
                      value: 'elevenlabs_clone',
                      child: Text('ElevenLabs Voices'),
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
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        StudioGradientButton(
          onPressed: _submitting ? null : _submit,
          loading: _submitting,
          icon: Icons.movie_creation_rounded,
          label: _submitting
              ? 'Starting Render...'
              : 'Render 9:16 Chat Story Video',
        ),
      ],
    );
  }
}

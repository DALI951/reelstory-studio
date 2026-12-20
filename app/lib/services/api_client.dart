import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/models.dart';

class ApiException implements Exception {
  ApiException(this.message, [this.statusCode]);

  final String message;
  final int? statusCode;

  @override
  String toString() =>
      statusCode != null ? 'HTTP $statusCode: $message' : message;
}

class ReelStoryApiClient {
  ReelStoryApiClient({
    required this.baseUrl,
    http.Client? httpClient,
  }) : _client = httpClient ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  String get normalizedBaseUrl => baseUrl.trim().replaceAll(RegExp(r'/+$'), '');

  Uri _uri(String path) => Uri.parse('$normalizedBaseUrl$path');

  String resolveOutputUrl(String relativeOrAbsolute) {
    if (relativeOrAbsolute.startsWith('http://') ||
        relativeOrAbsolute.startsWith('https://')) {
      return relativeOrAbsolute;
    }
    return '$normalizedBaseUrl$relativeOrAbsolute';
  }

  Future<HealthInfo> checkHealth() async {
    final resp = await _client
        .get(_uri('/health'))
        .timeout(const Duration(seconds: 10));
    _ensureSuccess(resp);
    return HealthInfo.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<JobItem> submitContinueReel({
    required String reelUrl,
    required String theme,
    required String tone,
    required bool stitchOriginalReel,
    required String ttsProvider,
    String? extraInstructions,
    int? messageCount,
  }) async {
    final resp = await _client
        .post(
          _uri('/api/jobs/continue-reel'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'reel_url': reelUrl.trim(),
            'theme': theme,
            'tone': tone,
            'stitch_original_reel': stitchOriginalReel,
            'tts_provider': ttsProvider,
            if (extraInstructions != null && extraInstructions.trim().isNotEmpty)
              'extra_instructions': extraInstructions.trim(),
            if (messageCount != null) 'message_count': messageCount,
          }),
        )
        .timeout(const Duration(seconds: 15));
    _ensureSuccess(resp);
    return JobItem.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<JobItem> submitCreateStory({
    required String prompt,
    required List<CharacterDraft> characters,
    required String theme,
    required String tone,
    required String ttsProvider,
    int? messageCount,
  }) async {
    final resp = await _client
        .post(
          _uri('/api/jobs/create-story'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'prompt': prompt.trim(),
            'characters': characters.map((c) => c.toJson()).toList(),
            'theme': theme,
            'tone': tone,
            'tts_provider': ttsProvider,
            if (messageCount != null) 'message_count': messageCount,
          }),
        )
        .timeout(const Duration(seconds: 15));
    _ensureSuccess(resp);
    return JobItem.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<JobItem> submitCreateFromScript({
    required String rawScript,
    required List<CharacterDraft> characters,
    required String theme,
    required String ttsProvider,
    String? chatTitle,
  }) async {
    final resp = await _client
        .post(
          _uri('/api/jobs/create-from-script'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'raw_script': rawScript.trim(),
            if (chatTitle != null && chatTitle.trim().isNotEmpty)
              'chat_title': chatTitle.trim(),
            'characters': characters.map((c) => c.toJson()).toList(),
            'theme': theme,
            'tts_provider': ttsProvider,
          }),
        )
        .timeout(const Duration(seconds: 20));
    _ensureSuccess(resp);
    return JobItem.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> getKeyStatus() async {
    final resp = await _client
        .get(_uri('/api/config/keys'))
        .timeout(const Duration(seconds: 10));
    _ensureSuccess(resp);
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> saveKeys({
    String? geminiApiKey,
    String? elevenLabsApiKey,
    String? geminiModel,
  }) async {
    final resp = await _client
        .post(
          _uri('/api/config/keys'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            if (geminiApiKey != null) 'gemini_api_key': geminiApiKey,
            if (elevenLabsApiKey != null) 'elevenlabs_api_key': elevenLabsApiKey,
            if (geminiModel != null) 'gemini_model': geminiModel,
          }),
        )
        .timeout(const Duration(seconds: 10));
    _ensureSuccess(resp);
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  /// Generates the Master AI Prompt locally (works even offline!) so users can
  /// paste it into ChatGPT, Gemini, or Claude and bring the result right back.
  static String buildMasterAiPrompt({
    required String topic,
    required String tone,
    required List<CharacterDraft> characters,
  }) {
    final cast = characters.isEmpty
        ? [
            CharacterDraft(name: 'Maya', gender: 'female', side: 'left'),
            CharacterDraft(name: 'Alex', gender: 'male', side: 'right'),
          ]
        : characters;

    final castList = List.generate(cast.length, (i) {
      final c = cast[i];
      return {
        'id': 'char_${i + 1}',
        'name': c.name.trim().isEmpty ? 'Person ${i + 1}' : c.name.trim(),
        'gender': c.gender,
        'side': c.side,
      };
    });

    final castJson = const JsonEncoder.withIndent('  ').convert(castList);
    final topicLine = topic.trim().isEmpty
        ? 'Story idea: [TYPE YOUR STORY IDEA HERE]'
        : 'Story idea: ${topic.trim()}';

    return '''You are writing a viral vertical 9:16 text-message chat story for ReelStory Studio.
$topicLine
Tone: $tone

RULES:
1. Return ONLY valid JSON matching the exact schema below (no extra text before or after).
2. There is NO message limit — write as many messages as needed to tell the complete story with tension, twists, and a satisfying ending.
3. Keep each message punchy (4-22 words) and natural to speak aloud via text-to-speech.
4. No markdown formatting or stage directions inside message text.
5. Keep character_id aligned with the characters array below.

EXACT JSON FORMAT:
{
  "chat_title": "${castList.first['name']}",
  "characters": $castJson,
  "lines": [
    {"character_id": "char_1", "text": "Wait... did you just hear that upstairs?", "emotion": "nervous"},
    {"character_id": "char_2", "text": "I am 20 minutes away. Nobody should be inside.", "emotion": "shocked"}
  ]
}''';
  }

  Future<List<JobItem>> listJobs({int limit = 50}) async {
    final resp = await _client
        .get(_uri('/api/jobs?limit=$limit'))
        .timeout(const Duration(seconds: 10));
    _ensureSuccess(resp);
    final raw = jsonDecode(resp.body) as List<dynamic>;
    return raw
        .map((e) => JobItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> deleteJob(String jobId) async {
    final resp = await _client
        .delete(_uri('/api/jobs/$jobId'))
        .timeout(const Duration(seconds: 10));
    _ensureSuccess(resp);
  }

  Future<List<ParkourClip>> listParkourClips() async {
    final resp = await _client
        .get(_uri('/api/parkour'))
        .timeout(const Duration(seconds: 10));
    _ensureSuccess(resp);
    final raw = (jsonDecode(resp.body) as Map<String, dynamic>)['clips']
            as List<dynamic>? ??
        [];
    return raw
        .map((e) => ParkourClip.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<ParkourClip> uploadParkourBytes({
    required String filename,
    required Uint8List bytes,
  }) async {
    final req = http.MultipartRequest('POST', _uri('/api/parkour/upload'));
    req.files.add(
      http.MultipartFile.fromBytes('file', bytes, filename: filename),
    );
    final streamed = await _client.send(req).timeout(const Duration(minutes: 2));
    final resp = await http.Response.fromStream(streamed);
    _ensureSuccess(resp);
    return ParkourClip.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<ParkourClip> downloadParkourFromUrl({
    required String url,
    String? filename,
  }) async {
    final resp = await _client
        .post(
          _uri('/api/parkour/download-url'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'url': url.trim(),
            if (filename != null && filename.trim().isNotEmpty)
              'filename': filename.trim(),
          }),
        )
        .timeout(const Duration(minutes: 3));
    _ensureSuccess(resp);
    return ParkourClip.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<ParkourClip> generateStarterParkour() async {
    final resp = await _client
        .post(_uri('/api/parkour/generate-starter'))
        .timeout(const Duration(minutes: 2));
    _ensureSuccess(resp);
    return ParkourClip.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<void> deleteParkourClip(String filename) async {
    final resp = await _client
        .delete(_uri('/api/parkour/${Uri.encodeComponent(filename)}'))
        .timeout(const Duration(seconds: 10));
    _ensureSuccess(resp);
  }

  void _ensureSuccess(http.Response resp) {
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return;
    }
    String detail = resp.body;
    try {
      final decoded = jsonDecode(resp.body);
      if (decoded is Map<String, dynamic> && decoded['detail'] != null) {
        detail = decoded['detail'].toString();
      }
    } catch (_) {}
    throw ApiException(detail, resp.statusCode);
  }
}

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
    int messageCount = 8,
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
            'message_count': messageCount,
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
    int messageCount = 8,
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
            'message_count': messageCount,
          }),
        )
        .timeout(const Duration(seconds: 15));
    _ensureSuccess(resp);
    return JobItem.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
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

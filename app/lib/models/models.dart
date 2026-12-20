/// Domain models for the ReelStory Studio Flutter client.
library;

class CharacterDraft {
  CharacterDraft({
    required this.name,
    this.gender = 'female',
    this.side = 'left',
    this.voiceId,
  });

  String name;
  String gender; // male | female | neutral
  String side; // left | right
  String? voiceId;

  Map<String, dynamic> toJson() => {
        'name': name.trim(),
        'gender': gender,
        'side': side,
        if (voiceId != null && voiceId!.trim().isNotEmpty)
          'voice_id': voiceId!.trim(),
      };
}

class JobItem {
  const JobItem({
    required this.jobId,
    required this.mode,
    required this.status,
    required this.progress,
    required this.stage,
    required this.theme,
    required this.createdAt,
    required this.updatedAt,
    this.title,
    this.error,
    this.outputVideoUrl,
  });

  final String jobId;
  final String mode;
  final String status;
  final int progress;
  final String stage;
  final String theme;
  final String? title;
  final String? error;
  final String? outputVideoUrl;
  final String createdAt;
  final String updatedAt;

  bool get isCompleted => status == 'completed';
  bool get isFailed => status == 'failed';
  bool get isActive => status == 'queued' || status == 'running';

  factory JobItem.fromJson(Map<String, dynamic> json) {
    return JobItem(
      jobId: json['job_id'] as String? ?? '',
      mode: json['mode'] as String? ?? 'create_story',
      status: json['status'] as String? ?? 'queued',
      progress: (json['progress'] as num?)?.toInt() ?? 0,
      stage: json['stage'] as String? ?? 'Queued',
      theme: json['theme'] as String? ?? 'imessage',
      title: json['title'] as String?,
      error: json['error'] as String?,
      outputVideoUrl: json['output_video_url'] as String?,
      createdAt: json['created_at'] as String? ?? '',
      updatedAt: json['updated_at'] as String? ?? '',
    );
  }
}

class HealthInfo {
  const HealthInfo({
    required this.status,
    required this.appEnv,
    required this.geminiModel,
    required this.mockMode,
    required this.parkourClips,
    required this.availableTtsProviders,
  });

  final String status;
  final String appEnv;
  final String geminiModel;
  final bool mockMode;
  final int parkourClips;
  final List<String> availableTtsProviders;

  factory HealthInfo.fromJson(Map<String, dynamic> json) {
    final providersRaw = json['available_tts_providers'] as List<dynamic>? ?? [];
    return HealthInfo(
      status: json['status'] as String? ?? 'unknown',
      appEnv: json['app_env'] as String? ?? 'unknown',
      geminiModel: json['gemini_model'] as String? ?? '',
      mockMode: json['mock_mode'] as bool? ?? false,
      parkourClips: (json['parkour_clips'] as num?)?.toInt() ?? 0,
      availableTtsProviders: providersRaw.map((e) => e.toString()).toList(),
    );
  }
}

class ParkourClip {
  const ParkourClip({
    required this.filename,
    required this.sizeBytes,
  });

  final String filename;
  final int sizeBytes;

  factory ParkourClip.fromJson(Map<String, dynamic> json) {
    return ParkourClip(
      filename: json['filename'] as String? ?? '',
      sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
    );
  }
}

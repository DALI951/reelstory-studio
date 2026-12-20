import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum VideoPlatform {
  instagram,
  tiktok,
  youtubeShorts,
  generic,
}

extension VideoPlatformLabel on VideoPlatform {
  String get displayName {
    switch (this) {
      case VideoPlatform.instagram:
        return 'Instagram Reel';
      case VideoPlatform.tiktok:
        return 'TikTok';
      case VideoPlatform.youtubeShorts:
        return 'YouTube Short';
      case VideoPlatform.generic:
        return 'Video Link';
    }
  }
}

/// Bridges Android's native `Intent.ACTION_SEND` (`text/plain`) into Flutter
/// over `MethodChannel("reelstory/share")` and auto-detects Instagram, TikTok,
/// and YouTube Shorts URLs.
class ShareReceiverService {
  ShareReceiverService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('reelstory/share');

  static final RegExp _urlRegex = RegExp(
    r'https?://[^\s<>"]+',
    caseSensitive: false,
  );
  static final RegExp _trailingPunctRegex = RegExp(r'''[.,);!?\]}>"']+$''');

  final MethodChannel _channel;
  final StreamController<String> _urlController =
      StreamController<String>.broadcast();
  bool _initialized = false;

  Stream<String> get sharedUrls => _urlController.stream;

  static String? extractUrl(String? rawText) {
    if (rawText == null || rawText.trim().isEmpty) {
      return null;
    }
    final match = _urlRegex.firstMatch(rawText);
    if (match == null) {
      return null;
    }
    return match.group(0)?.replaceAll(_trailingPunctRegex, '');
  }

  static VideoPlatform? detectPlatform(String? rawText) {
    final extracted = extractUrl(rawText);
    if (extracted == null) {
      return null;
    }
    final uri = Uri.tryParse(extracted);
    final host = (uri?.host ?? '').toLowerCase();
    if (host.isEmpty) {
      return null;
    }
    if (host.contains('instagram.com') || host.contains('instagr.am')) {
      return VideoPlatform.instagram;
    }
    if (host.contains('tiktok.com')) {
      return VideoPlatform.tiktok;
    }
    if (host.contains('youtube.com') || host.contains('youtu.be')) {
      return VideoPlatform.youtubeShorts;
    }
    return VideoPlatform.generic;
  }

  Future<String?> initialize() async {
    if (_initialized) {
      return null;
    }
    _initialized = true;

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSharedText') {
        final raw = call.arguments as String?;
        final extracted = extractUrl(raw);
        if (extracted != null) {
          _urlController.add(extracted);
        }
      }
    });

    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }

    try {
      final initial =
          await _channel.invokeMethod<String>('getInitialSharedText');
      final extracted = extractUrl(initial);
      if (extracted != null) {
        _urlController.add(extracted);
      }
      return extracted;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  void dispose() {
    _urlController.close();
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Bridges Android's native `Intent.ACTION_SEND` (`text/plain`) into Flutter
/// over `MethodChannel("reelstory/share")` without third-party sharing plugins.
class ShareReceiverService {
  ShareReceiverService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('reelstory/share');

  static final RegExp _urlRegex = RegExp(
    r'https?://[^\s<>"]+',
    caseSensitive: false,
  );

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
    return match?.group(0);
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

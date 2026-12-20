import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsStore extends ChangeNotifier {
  static const String _backendUrlKey = 'reelstory_backend_url';

  String _backendUrl = _defaultBackendUrl();
  bool _loaded = false;

  String get backendUrl => _backendUrl;
  bool get loaded => _loaded;

  static String _defaultBackendUrl() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000';
    }
    return 'http://localhost:8000';
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_backendUrlKey);
      if (saved != null && saved.trim().isNotEmpty) {
        _backendUrl = saved.trim();
      }
    } catch (_) {
      // Fallback to default URL if preferences storage is unavailable in tests.
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> setBackendUrl(String url) async {
    final cleaned = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (cleaned.isEmpty) {
      return;
    }
    _backendUrl = cleaned;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_backendUrlKey, cleaned);
    } catch (_) {}
  }
}

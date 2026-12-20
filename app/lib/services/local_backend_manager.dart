import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Manages the bundled local Windows backend engine (`engine\backend_server.exe`)
/// and discovers PC Studio servers on the local Wi-Fi network from Android phones.
class LocalBackendManager extends ChangeNotifier {
  Process? _process;
  bool _running = false;
  bool _starting = false;
  String _statusMessage = 'Not checked yet';
  List<String> _lanUrls = [];

  bool get isRunning => _running;
  bool get isStarting => _starting;
  String get statusMessage => _statusMessage;
  List<String> get lanUrls => List.unmodifiable(_lanUrls);
  bool get isDesktopWindows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  Future<void> refreshLanUrls() async {
    if (kIsWeb) return;
    final found = <String>[];
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in interfaces) {
        final name = iface.name.toLowerCase();
        if (name.contains('vethernet') ||
            name.contains('loopback') ||
            name.contains('wsl') ||
            name.contains('vmware') ||
            name.contains('virtualbox')) {
          continue;
        }
        for (final addr in iface.addresses) {
          if (addr.address.startsWith('169.254.')) continue;
          found.add('http://${addr.address}:8000');
        }
      }
    } catch (_) {}
    _lanUrls = found;
    notifyListeners();
  }

  Future<bool> _pingLocalHealth() async {
    try {
      final resp = await http
          .get(Uri.parse('http://127.0.0.1:8000/health'))
          .timeout(const Duration(seconds: 2));
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// On Windows PC, automatically starts the bundled `engine\backend_server.exe`
  /// if port 8000 is not already serving.
  Future<bool> ensureLocalBackendRunning() async {
    if (!isDesktopWindows) return false;
    await refreshLanUrls();

    if (await _pingLocalHealth()) {
      _running = true;
      _starting = false;
      _statusMessage = 'Local engine running on port 8000';
      notifyListeners();
      return true;
    }

    final exeDir = File(Platform.resolvedExecutable).parent;
    final bundledEngine = File('${exeDir.path}\\engine\\backend_server.exe');

    if (!bundledEngine.existsSync()) {
      _running = false;
      _starting = false;
      _statusMessage =
          'Bundled engine not found at ${bundledEngine.path}. Connect to a remote server URL below.';
      notifyListeners();
      return false;
    }

    _starting = true;
    _statusMessage = 'Starting built-in ReelStory engine...';
    notifyListeners();

    try {
      _process = await Process.start(
        bundledEngine.path,
        const [],
        workingDirectory: bundledEngine.parent.path,
        mode: ProcessStartMode.normal,
      );

      // Wait up to 25 seconds for FastAPI to come online
      for (var i = 0; i < 50; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (await _pingLocalHealth()) {
          _running = true;
          _starting = false;
          _statusMessage = 'Built-in local engine running (ready for PC & Wi-Fi)';
          notifyListeners();
          return true;
        }
      }

      _running = false;
      _starting = false;
      _statusMessage = 'Local engine took too long to start. Try Restart Engine.';
      notifyListeners();
      return false;
    } catch (e) {
      _running = false;
      _starting = false;
      _statusMessage = 'Could not start built-in engine: $e';
      notifyListeners();
      return false;
    }
  }

  Future<void> stopLocalBackend() async {
    _process?.kill();
    _process = null;
    _running = false;
    _statusMessage = 'Local engine stopped';
    notifyListeners();
  }

  /// Scans the current Wi-Fi `/24` subnet for a PC running ReelStory Studio on port 8000.
  Future<String?> discoverPcBackendOnWifi() async {
    if (kIsWeb) return null;
    final subnets = <String>{};
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          final parts = addr.address.split('.');
          if (parts.length == 4 &&
              !addr.address.startsWith('169.254.') &&
              !addr.address.startsWith('127.')) {
            subnets.add('${parts[0]}.${parts[1]}.${parts[2]}');
          }
        }
      }
    } catch (_) {}

    if (subnets.isEmpty) {
      subnets.addAll(['192.168.1', '192.168.0', '10.0.0']);
    }

    final client = http.Client();
    try {
      for (final subnet in subnets) {
        // Probe in fast parallel batches of 32 hosts
        for (var start = 1; start <= 254; start += 32) {
          final end = (start + 31).clamp(1, 254);
          final futures = <Future<String?>>[];
          for (var host = start; host <= end; host++) {
            final url = 'http://$subnet.$host:8000';
            futures.add(_probeUrl(client, url));
          }
          final results = await Future.wait(futures);
          for (final hit in results) {
            if (hit != null) return hit;
          }
        }
      }
    } finally {
      client.close();
    }
    return null;
  }

  Future<String?> _probeUrl(http.Client client, String baseUrl) async {
    try {
      final resp = await client
          .get(Uri.parse('$baseUrl/health'))
          .timeout(const Duration(milliseconds: 550));
      if (resp.statusCode == 200 && resp.body.contains('gemini_model')) {
        return baseUrl;
      }
    } catch (_) {}
    return null;
  }

  @override
  void dispose() {
    _process?.kill();
    super.dispose();
  }
}

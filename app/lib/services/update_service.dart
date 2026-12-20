import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class ReleaseInfo {
  const ReleaseInfo({
    required this.latestVersion,
    required this.currentVersion,
    required this.releaseNotes,
    required this.releaseUrl,
    this.downloadUrl,
    this.assetName,
  });

  final String latestVersion;
  final String currentVersion;
  final String releaseNotes;
  final String releaseUrl;
  final String? downloadUrl;
  final String? assetName;
}

/// Checks GitHub Releases (`DALI951/reelstory-studio`) for newer app versions,
/// downloads APK updates directly on Android and launches the native installer,
/// or opens the Windows release ZIP download.
class UpdateService {
  UpdateService._();
  static final UpdateService _instance = UpdateService._();
  factory UpdateService() => _instance;

  static const String repo = 'DALI951/reelstory-studio';
  static const String _apiUrl =
      'https://api.github.com/repos/$repo/releases/latest';
  static const String _dismissedKey = 'reelstory_dismissed_version';
  static const String _lastCheckKey = 'reelstory_last_update_check';
  static const MethodChannel _updaterChannel =
      MethodChannel('reelstory/updater');

  static int compareVersions(String a, String b) {
    final aParts = a
        .replaceFirst(RegExp(r'^v'), '')
        .split('+')
        .first
        .split('.')
        .map(int.tryParse)
        .toList();
    final bParts = b
        .replaceFirst(RegExp(r'^v'), '')
        .split('+')
        .first
        .split('.')
        .map(int.tryParse)
        .toList();
    final len = aParts.length > bParts.length ? aParts.length : bParts.length;
    for (var i = 0; i < len; i++) {
      final av = i < aParts.length ? (aParts[i] ?? 0) : 0;
      final bv = i < bParts.length ? (bParts[i] ?? 0) : 0;
      if (av != bv) return av.compareTo(bv);
    }
    return 0;
  }

  Future<String> getCurrentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return info.version;
    } catch (_) {
      return '1.0.0';
    }
  }

  Future<ReleaseInfo?> fetchAvailableUpdate({
    bool ignoreCooldown = false,
    http.Client? client,
  }) async {
    if (kIsWeb) return null;

    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {}

    if (!ignoreCooldown && prefs != null) {
      final lastCheck = prefs.getInt(_lastCheckKey) ?? 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - lastCheck < 30 * 60 * 1000) {
        return null;
      }
    }

    final httpClient = client ?? http.Client();
    try {
      final resp = await httpClient.get(
        Uri.parse(_apiUrl),
        headers: {'Accept': 'application/vnd.github+json'},
      ).timeout(const Duration(seconds: 12));

      if (resp.statusCode != 200) {
        return null;
      }
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final tagName = (data['tag_name'] as String? ?? '').trim();
      if (tagName.isEmpty) return null;

      final latestVersion = tagName.replaceFirst(RegExp(r'^v'), '');
      final currentVersion = await getCurrentVersion();

      if (prefs != null) {
        await prefs.setInt(
          _lastCheckKey,
          DateTime.now().millisecondsSinceEpoch,
        );
      }

      if (compareVersions(latestVersion, currentVersion) <= 0) {
        return null;
      }

      if (!ignoreCooldown && prefs != null) {
        final dismissed = prefs.getString(_dismissedKey);
        if (dismissed == latestVersion) {
          return null;
        }
      }

      final assets = (data['assets'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .toList();

      Map<String, dynamic>? matchedAsset;
      if (defaultTargetPlatform == TargetPlatform.android) {
        for (final asset in assets) {
          final name = (asset['name'] as String? ?? '').toLowerCase();
          if (name.endsWith('.apk')) {
            matchedAsset = asset;
            break;
          }
        }
      } else if (defaultTargetPlatform == TargetPlatform.windows) {
        // Prefer Setup .exe installer over portable .zip
        for (final asset in assets) {
          final name = (asset['name'] as String? ?? '').toLowerCase();
          if (name.endsWith('.exe')) {
            matchedAsset = asset;
            break;
          }
        }
        if (matchedAsset == null) {
          for (final asset in assets) {
            final name = (asset['name'] as String? ?? '').toLowerCase();
            if (name.endsWith('.zip')) {
              matchedAsset = asset;
              break;
            }
          }
        }
      }

      return ReleaseInfo(
        latestVersion: latestVersion,
        currentVersion: currentVersion,
        releaseNotes: (data['body'] as String? ?? '').trim(),
        releaseUrl: (data['html_url'] as String? ??
                'https://github.com/$repo/releases/latest')
            .trim(),
        downloadUrl: matchedAsset?['browser_download_url'] as String?,
        assetName: matchedAsset?['name'] as String?,
      );
    } catch (_) {
      return null;
    } finally {
      if (client == null) {
        httpClient.close();
      }
    }
  }

  Future<bool> checkAndPrompt(
    BuildContext context, {
    bool force = false,
  }) async {
    final release = await fetchAvailableUpdate(ignoreCooldown: force);
    if (!context.mounted) return false;
    if (release == null) {
      if (force) {
        final version = await getCurrentVersion();
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('You are on the latest version (v$version).')),
          );
        }
      }
      return false;
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _UpdateDialog(release: release),
    );
    return true;
  }

  Future<void> dismissVersion(String version) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_dismissedKey, version);
    } catch (_) {}
  }

  Future<void> downloadAndInstallAndroidApk({
    required String downloadUrl,
    required void Function(double progress) onProgress,
  }) async {
    final request = http.Request('GET', Uri.parse(downloadUrl));
    final response = await request.send();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('APK download failed (HTTP ${response.statusCode})');
    }

    final cacheDir = await getTemporaryDirectory();
    final apkFile = File('${cacheDir.path}/reelstory-update.apk');
    final sink = apkFile.openWrite();
    final totalBytes = response.contentLength ?? 0;
    var received = 0;

    try {
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (totalBytes > 0) {
          onProgress((received / totalBytes).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }

    await _updaterChannel.invokeMethod<void>('installApk', {
      'path': apkFile.path,
    });
  }

  Future<void> downloadAndRunWindowsInstaller({
    required String downloadUrl,
    required void Function(double progress) onProgress,
  }) async {
    final request = http.Request('GET', Uri.parse(downloadUrl));
    final response = await request.send();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Installer download failed (HTTP ${response.statusCode})');
    }

    final cacheDir = await getTemporaryDirectory();
    final exeFile = File('${cacheDir.path}\\ReelStory-Studio-Setup.exe');
    final sink = exeFile.openWrite();
    final totalBytes = response.contentLength ?? 0;
    var received = 0;

    try {
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (totalBytes > 0) {
          onProgress((received / totalBytes).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }

    await Process.start(
      exeFile.path,
      ['/SILENT', '/CLOSEAPPLICATIONS', '/RESTARTAPPLICATIONS'],
      mode: ProcessStartMode.detached,
    );
    exit(0);
  }
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.release});

  final ReleaseInfo release;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _downloading = false;
  double _progress = 0;
  String? _error;

  Future<void> _startUpdate() async {
    final url = widget.release.downloadUrl ?? widget.release.releaseUrl;

    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        widget.release.downloadUrl != null &&
        widget.release.downloadUrl!.toLowerCase().endsWith('.apk')) {
      setState(() {
        _downloading = true;
        _progress = 0;
        _error = null;
      });
      try {
        await UpdateService().downloadAndInstallAndroidApk(
          downloadUrl: widget.release.downloadUrl!,
          onProgress: (p) {
            if (mounted) setState(() => _progress = p);
          },
        );
        if (mounted) Navigator.of(context).pop();
      } catch (e) {
        if (mounted) {
          setState(() {
            _downloading = false;
            _error = e.toString();
          });
        }
      }
      return;
    }

    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.windows &&
        widget.release.downloadUrl != null &&
        widget.release.downloadUrl!.toLowerCase().endsWith('.exe')) {
      setState(() {
        _downloading = true;
        _progress = 0;
        _error = null;
      });
      try {
        await UpdateService().downloadAndRunWindowsInstaller(
          downloadUrl: widget.release.downloadUrl!,
          onProgress: (p) {
            if (mounted) setState(() => _progress = p);
          },
        );
      } catch (e) {
        if (mounted) {
          setState(() {
            _downloading = false;
            _error = e.toString();
          });
        }
      }
      return;
    }

    final uri = Uri.parse(url);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Update Available: v${widget.release.latestVersion}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Current version: v${widget.release.currentVersion}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (widget.release.releaseNotes.isNotEmpty)
              Text(widget.release.releaseNotes)
            else
              const Text(
                'A new release of ReelStory Studio is ready to download and install.',
              ),
            if (_downloading) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(value: _progress > 0 ? _progress : null),
              const SizedBox(height: 6),
              Text(
                _progress > 0
                    ? 'Downloading installer… ${(_progress * 100).toStringAsFixed(0)}%'
                    : 'Downloading update…',
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (!_downloading)
          TextButton(
            onPressed: () async {
              await UpdateService().dismissVersion(widget.release.latestVersion);
              if (context.mounted) Navigator.of(context).pop();
            },
            child: const Text('Later'),
          ),
        FilledButton.icon(
          onPressed: _downloading ? null : _startUpdate,
          icon: const Icon(Icons.system_update),
          label: Text(_downloading ? 'Downloading…' : 'Update Now'),
        ),
      ],
    );
  }
}

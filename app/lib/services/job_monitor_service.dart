import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';
import 'api_client.dart';

/// Polls active render jobs in the background across the whole app and sends
/// native Android / Windows notifications as soon as any job finishes or fails.
class JobMonitorService extends ChangeNotifier {
  static const MethodChannel _notifyChannel = MethodChannel('reelstory/notify');

  final Map<String, String> _knownStatuses = {};
  List<JobItem> _jobs = [];
  String _backendUrl = '';
  String? _lastError;
  bool _loading = false;
  Timer? _timer;
  bool _disposed = false;

  void Function(String title, String message, bool isError)? onInAppAlert;

  List<JobItem> get jobs => List.unmodifiable(_jobs);
  String? get lastError => _lastError;
  bool get loading => _loading;
  int get activeJobCount => _jobs.where((j) => j.isActive).length;

  Future<void> requestNotificationPermission() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _notifyChannel.invokeMethod<void>('requestPermission');
    } catch (_) {}
  }

  void configure({
    required String backendUrl,
    bool startPolling = true,
  }) {
    if (_backendUrl == backendUrl && _timer != null) return;
    _backendUrl = backendUrl;
    _timer?.cancel();
    _timer = null;

    if (startPolling && backendUrl.trim().isNotEmpty) {
      refreshNow();
      _timer = Timer.periodic(
        const Duration(seconds: 3),
        (_) => _pollSilently(),
      );
    }
  }

  Future<void> refreshNow() async {
    if (_backendUrl.trim().isEmpty || _disposed) return;
    _loading = _jobs.isEmpty;
    notifyListeners();
    await _pollSilently();
  }

  Future<void> _pollSilently() async {
    if (_backendUrl.trim().isEmpty || _disposed) return;
    try {
      final api = ReelStoryApiClient(baseUrl: _backendUrl);
      final latest = await api.listJobs();
      if (_disposed) return;

      for (final job in latest) {
        final prev = _knownStatuses[job.jobId];
        if (prev != null &&
            (prev == 'queued' || prev == 'running') &&
            (job.isCompleted || job.isFailed)) {
          final title = job.isCompleted
              ? 'ReelStory Ready!'
              : 'Render Failed';
          final body = job.isCompleted
              ? '"${job.title ?? job.jobId}" finished rendering. Open Jobs to watch & share!'
              : '"${job.title ?? job.jobId}" failed: ${job.error ?? "Unknown error"}';
          await _sendOsNotification(title: title, body: body);
          onInAppAlert?.call(title, body, job.isFailed);
        }
        _knownStatuses[job.jobId] = job.status;
      }

      _jobs = latest;
      _loading = false;
      _lastError = null;
      notifyListeners();
    } catch (e) {
      if (_disposed) return;
      _loading = false;
      _lastError = e.toString();
      notifyListeners();
    }
  }

  Future<void> _sendOsNotification({
    required String title,
    required String body,
  }) async {
    if (kIsWeb) return;
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        await _notifyChannel.invokeMethod<void>('showNotification', {
          'title': title,
          'body': body,
        });
      } catch (_) {}
      return;
    }

    if (defaultTargetPlatform == TargetPlatform.windows) {
      // Lightweight Windows notification balloon via built-in PowerShell WinForms
      final safeTitle = title.replaceAll("'", "''");
      final safeBody = body.replaceAll("'", "''");
      try {
        await Process.start(
          'powershell',
          [
            '-NoProfile',
            '-WindowStyle',
            'Hidden',
            '-Command',
            "Add-Type -AssemblyName System.Windows.Forms; "
                "\$n = New-Object System.Windows.Forms.NotifyIcon; "
                "\$n.Icon = [System.Drawing.SystemIcons]::Information; "
                "\$n.BalloonTipTitle = '$safeTitle'; "
                "\$n.BalloonTipText = '$safeBody'; "
                "\$n.Visible = \$true; "
                "\$n.ShowBalloonTip(5000); "
                "Start-Sleep -Seconds 6; "
                "\$n.Dispose()",
          ],
          mode: ProcessStartMode.detached,
        );
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}

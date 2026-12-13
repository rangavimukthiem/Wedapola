import 'dart:async';

import 'package:flutter/widgets.dart';

/// Periodically refreshes a listing or screen while the app is in the foreground
/// and triggers a throttled refresh whenever the app resumes from background.
class AutoRefreshController with WidgetsBindingObserver {
  AutoRefreshController({
    required this.onRefresh,
    this.interval = const Duration(seconds: 20),
    this.resumeCooldown = const Duration(seconds: 5),
    this.shouldRefresh,
  });

  final Future<void> Function() onRefresh;
  final Duration interval;
  final Duration resumeCooldown;
  final bool Function()? shouldRefresh;

  Timer? _timer;
  bool _started = false;
  bool _disposed = false;
  bool _inFlight = false;
  bool _appResumed = true;
  DateTime? _lastRefreshAt;

  void start({bool immediate = false}) {
    if (_disposed) return;
    if (!_started) {
      _started = true;
      WidgetsBinding.instance.addObserver(this);
    }
    _timer?.cancel();
    _timer = Timer.periodic(interval, (_) {
      if (_appResumed && (shouldRefresh?.call() ?? true)) {
        unawaited(trigger());
      }
    });
    if (immediate && (shouldRefresh?.call() ?? true)) {
      unawaited(trigger());
    }
  }

  Future<void> trigger() async {
    if (_disposed || _inFlight) return;
    if (!(shouldRefresh?.call() ?? true)) return;
    _inFlight = true;
    _lastRefreshAt = DateTime.now();
    try {
      await onRefresh();
    } finally {
      _inFlight = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    if (!_appResumed || _disposed) return;
    final last = _lastRefreshAt;
    if ((last == null || DateTime.now().difference(last) >= resumeCooldown) &&
        (shouldRefresh?.call() ?? true)) {
      unawaited(trigger());
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    if (_started) {
      WidgetsBinding.instance.removeObserver(this);
      _started = false;
    }
  }
}

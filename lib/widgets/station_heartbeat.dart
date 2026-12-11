import 'dart:async';
import 'package:flutter/material.dart';
import '../api/api_client.dart';

/// Tells the server a staff member is still on shift, so it doesn't release
/// their support stations (it does after 10 quiet minutes). Runs while the app
/// is on screen, like the website does while its tab is visible.
class StationHeartbeat extends StatefulWidget {
  final ApiClient api;

  /// Called after coming back to the app, when stations may have changed.
  final VoidCallback? onResume;
  final Widget child;

  static const interval = Duration(seconds: 30);

  const StationHeartbeat({
    super.key,
    required this.api,
    this.onResume,
    required this.child,
  });

  @override
  State<StationHeartbeat> createState() => _StationHeartbeatState();
}

class _StationHeartbeatState extends State<StationHeartbeat>
    with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Already running after a brief interruption such as a system dialog.
      if (_timer != null) return;
      _start().then((_) {
        if (mounted) widget.onResume?.call();
      });
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _timer?.cancel();
      _timer = null;
    }
  }

  Future<void> _start() {
    _timer?.cancel();
    _timer = Timer.periodic(StationHeartbeat.interval, (_) => _beat());
    return _beat();
  }

  Future<void> _beat() async {
    try {
      await widget.api.post('/api/support-rooms/heartbeat/');
    } catch (e) {
      // Usually a brief network drop; the next beat tries again.
      debugPrint('Station heartbeat failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

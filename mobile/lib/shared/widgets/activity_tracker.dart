import 'package:flutter/widgets.dart';

import '../../core/services/session_manager.dart';

/// Wraps [child] to record user interactions for inactivity tracking.
class ActivityTracker extends StatelessWidget {
  final Widget child;
  const ActivityTracker({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => SessionManager.instance.recordActivity(),
      child: child,
    );
  }
}

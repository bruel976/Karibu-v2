import 'dart:ui';

import 'package:shared_preferences/shared_preferences.dart';

/// Manages user session lifecycle: inactivity tracking and token timing.
class SessionManager {
  SessionManager._(this._prefs);

  static SessionManager? _instance;
  final SharedPreferences _prefs;

  static const _kLastActivity = 'auth.lastActivity';
  static const _kTokenIssuedAt = 'auth.tokenIssuedAt';

  /// Inactivity threshold before automatic logout.
  static const inactivityTimeout = Duration(minutes: 30);

  /// Proactive refresh threshold — refresh when token age exceeds this.
  static const tokenRefreshThreshold = Duration(minutes: 50);

  /// Initialise the singleton. Must be called once at app startup.
  static Future<SessionManager> init() async {
    if (_instance != null) return _instance!;
    final prefs = await SharedPreferences.getInstance();
    _instance = SessionManager._(prefs);
    return _instance!;
  }

  /// Returns the initialised instance. Throws if [init] was not called.
  static SessionManager get instance {
    assert(_instance != null, 'SessionManager.init() must be called first');
    return _instance!;
  }

  // ---------- Activity tracking ----------

  /// Record a user interaction (tap, scroll, etc.).
  void recordActivity() {
    _prefs.setInt(_kLastActivity, DateTime.now().millisecondsSinceEpoch);
  }

  /// Whether the session has been inactive longer than [inactivityTimeout].
  bool isSessionExpired() {
    final last = _prefs.getInt(_kLastActivity);
    if (last == null) return false; // no activity recorded yet
    final elapsed = DateTime.now().difference(
      DateTime.fromMillisecondsSinceEpoch(last),
    );
    return elapsed > inactivityTimeout;
  }

  /// Checks inactivity and calls [onExpired] when the session has timed out.
  void checkAndHandleExpiry(VoidCallback onExpired) {
    if (isSessionExpired()) onExpired();
  }

  // ---------- Token timing ----------

  /// Record when a fresh access token was obtained.
  void recordTokenIssue() {
    _prefs.setInt(_kTokenIssuedAt, DateTime.now().millisecondsSinceEpoch);
  }

  /// Whether the current access token is older than [tokenRefreshThreshold].
  bool isTokenStale() {
    final issued = _prefs.getInt(_kTokenIssuedAt);
    if (issued == null) return false;
    final age = DateTime.now().difference(
      DateTime.fromMillisecondsSinceEpoch(issued),
    );
    return age > tokenRefreshThreshold;
  }

  /// Clear all session-related timestamps (on logout).
  Future<void> clear() async {
    await _prefs.remove(_kLastActivity);
    await _prefs.remove(_kTokenIssuedAt);
  }
}

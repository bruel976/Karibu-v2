import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../services/session_manager.dart';

/// API client for the Karibu backend.
///
/// Base URL resolves from `karibu.apiUrl` in SharedPreferences (override set
/// from the profile screen), then compile-time `--dart-define=KARIBU_API_URL=...`,
/// then falls back to `http://10.0.2.2:8000/api` (Android emulator →
/// `php artisan serve` on the host).
class ApiClient {
  ApiClient._({required this.baseUrl, required this.prefs});

  static const _kAccessKey = 'auth.accessToken';
  static const _kRefreshKey = 'auth.refreshToken';
  static const _kDeviceKey = 'auth.deviceId';
  static const _kUserIdKey = 'auth.userId';
  static const _kRoleKey = 'auth.role';
  static const _kTenantKey = 'auth.tenantId';

  static const String _envBaseUrl = String.fromEnvironment(
    'KARIBU_API_URL',
    defaultValue: 'http://10.0.2.2:8000/api',
  );

  /// Délais d'attente. Sans eux, un réseau **dégradé mais pas coupé** — le cas
  /// courant à Mayotte — laisse la requête pendante indéfiniment : l'utilisateur
  /// reste sur un bouton qui tourne, et le repli hors ligne ne se déclenche
  /// jamais puisqu'aucune erreur n'est levée.
  ///
  /// Trois valeurs, car les charges utiles n'ont rien de comparable :
  /// une lecture JSON est courte, un pointage transporte une photo et une
  /// signature en base64, un export PDF se compte en centaines de kilooctets.
  static const Duration readTimeout = Duration(seconds: 20);
  static const Duration writeTimeout = Duration(seconds: 45);
  static const Duration downloadTimeout = Duration(seconds: 90);

  /// Message porté par les [TimeoutException] levées ici. Les couches hors
  /// ligne le reconnaissent comme une erreur réseau (cf.
  /// `PointageRepository.isRetryableError`).
  static const String timeoutMessage =
      'Délai dépassé — réseau trop lent (timeout)';

  final String baseUrl;
  final SharedPreferences prefs;

  static Future<ApiClient> create() async {
    final prefs = await SharedPreferences.getInstance();
    final url = resolveBaseUrl(prefs);
    return ApiClient._(baseUrl: url, prefs: prefs);
  }

  /// Clé du réglage de profil qui force l'URL de l'API (prioritaire sur
  /// `--dart-define`). Voir l'écran de profil (« Serveur »).
  static const String apiUrlPreferenceKey = 'karibu.apiUrl';

  static String resolveBaseUrl(SharedPreferences prefs) {
    final configured = prefs.getString(apiUrlPreferenceKey)?.trim();
    if (configured != null && configured.isNotEmpty) {
      return _normalizeBaseUrl(configured);
    }
    return _normalizeBaseUrl(_envBaseUrl);
  }

  static String _normalizeBaseUrl(String url) {
    final trimmed = url.trim();
    if (!kIsWeb) return trimmed;

    // `10.0.2.2` is only valid inside the Android emulator. On Flutter web we
    // should talk to the backend on the current machine instead.
    if (trimmed.contains('10.0.2.2')) {
      final base = Uri.base;
      final scheme = base.scheme.isNotEmpty ? base.scheme : 'http';
      final host = base.host.isNotEmpty ? base.host : 'localhost';
      return '$scheme://$host:8000/api';
    }
    return trimmed;
  }

  String? get accessToken => prefs.getString(_kAccessKey);
  String? get refreshToken => prefs.getString(_kRefreshKey);
  String? get userId => prefs.getString(_kUserIdKey);
  String? get role => prefs.getString(_kRoleKey);
  String? get tenantId => prefs.getString(_kTenantKey);

  String get deviceId {
    final existing = prefs.getString(_kDeviceKey);
    if (existing != null) return existing;
    final id = 'flutter-${DateTime.now().millisecondsSinceEpoch}';
    prefs.setString(_kDeviceKey, id);
    return id;
  }

  Future<void> setSession({
    required String accessToken,
    required String refreshToken,
    required String userId,
    required String role,
    String? tenantId,
  }) async {
    await prefs.setString(_kAccessKey, accessToken);
    await prefs.setString(_kRefreshKey, refreshToken);
    await prefs.setString(_kUserIdKey, userId);
    await prefs.setString(_kRoleKey, role);
    if (tenantId != null) {
      await prefs.setString(_kTenantKey, tenantId);
    } else {
      await prefs.remove(_kTenantKey);
    }
    SessionManager.instance.recordTokenIssue();
    SessionManager.instance.recordActivity();
  }

  Future<void> clearSession() async {
    await prefs.remove(_kAccessKey);
    await prefs.remove(_kRefreshKey);
    await prefs.remove(_kUserIdKey);
    await prefs.remove(_kRoleKey);
    await prefs.remove(_kTenantKey);
    await SessionManager.instance.clear();
  }

  /// Persiste un couple de jetons renvoyé par l'API (login, refresh,
  /// change-password). Clés snake_case : access_token / refresh_token.
  Future<void> storeTokens(Map<String, dynamic> tokens) async {
    final access = tokens['access_token'];
    if (access is String && access.isNotEmpty) {
      await prefs.setString(_kAccessKey, access);
    }
    final refresh = tokens['refresh_token'];
    if (refresh is String && refresh.isNotEmpty) {
      await prefs.setString(_kRefreshKey, refresh);
    }
    SessionManager.instance.recordTokenIssue();
  }

  /// Applique un délai d'attente à un appel `http`, et normalise le dépassement
  /// en [TimeoutException] portant [timeoutMessage].
  static Future<http.Response> _withTimeout(
    Future<http.Response> request,
    Duration timeout,
  ) {
    return request.timeout(
      timeout,
      onTimeout: () => throw TimeoutException(timeoutMessage, timeout),
    );
  }

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, String>? query,
    bool authed = true,
  }) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    final res = await _withTimeout(
      http.get(uri, headers: _headers(authed)),
      readTimeout,
    );
    return _decode(res, authed: authed, retry: () => get(path, query: query, authed: authed));
  }

  Future<Uint8List> getBytes(
    String path, {
    Map<String, String>? query,
    bool authed = true,
  }) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    final res = await _withTimeout(
      http.get(uri, headers: _headers(authed)),
      downloadTimeout,
    );
    return _decodeBytes(res, authed: authed, retry: () => getBytes(path, query: query, authed: authed));
  }

  Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> body, {
    bool authed = true,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final res = await _withTimeout(
      http.post(uri, headers: _headers(authed), body: jsonEncode(body)),
      writeTimeout,
    );
    return _decode(res, authed: authed, retry: () => post(path, body, authed: authed));
  }

  Future<Map<String, dynamic>> patch(
    String path,
    Map<String, dynamic> body, {
    bool authed = true,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final res = await _withTimeout(
      http.patch(uri, headers: _headers(authed), body: jsonEncode(body)),
      writeTimeout,
    );
    return _decode(res, authed: authed, retry: () => patch(path, body, authed: authed));
  }

  Future<Map<String, dynamic>> put(
    String path,
    Map<String, dynamic> body, {
    bool authed = true,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final res = await _withTimeout(
      http.put(uri, headers: _headers(authed), body: jsonEncode(body)),
      writeTimeout,
    );
    return _decode(res, authed: authed, retry: () => put(path, body, authed: authed));
  }

  Future<Map<String, dynamic>> delete(
    String path, {
    bool authed = true,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final res = await _withTimeout(
      http.delete(uri, headers: _headers(authed)),
      readTimeout,
    );
    return _decode(res, authed: authed, retry: () => delete(path, authed: authed));
  }

  /// Whether a proactive refresh is already in progress.
  bool _refreshing = false;

  Map<String, String> _headers(bool authed) {
    final h = <String, String>{'content-type': 'application/json'};
    if (authed) {
      final tok = accessToken;
      if (tok != null) h['authorization'] = 'Bearer $tok';
      // Proactive refresh when the token is about to expire.
      if (!_refreshing && SessionManager.instance.isTokenStale()) {
        _proactiveRefresh();
      }
    }
    return h;
  }

  /// Fire-and-forget background refresh so the next request uses a fresh token.
  Future<void> _proactiveRefresh() async {
    _refreshing = true;
    try {
      await _tryRefresh();
    } finally {
      _refreshing = false;
    }
  }

  Future<Map<String, dynamic>> _decode(
    http.Response res, {
    required bool authed,
    required Future<Map<String, dynamic>> Function() retry,
  }) async {
    if (res.statusCode == 401 && authed && await _tryRefresh()) {
      return retry();
    }
    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (res.body.isEmpty) return <String, dynamic>{};
      // Un proxy peut renvoyer un 200 accompagné d'une page HTML (portail
      // captif, page de maintenance). Sans garde, l'utilisateur lirait
      // « FormatException: Unexpected character ».
      final decoded = _tryDecodeJson(res.body);
      if (decoded is Map<String, dynamic>) return decoded;
      throw ApiError(
        res.statusCode,
        'INVALID_RESPONSE',
        'Réponse inattendue du serveur — vérifiez votre connexion.',
      );
    }
    throw _errorFromResponse(res);
  }

  /// Décode du JSON sans jamais lever : renvoie `null` si le corps n'est pas du
  /// JSON (page HTML d'un proxy, corps tronqué par une coupure réseau…).
  static Object? _tryDecodeJson(String body) {
    if (body.isEmpty) return null;
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List> _decodeBytes(
    http.Response res, {
    required bool authed,
    required Future<Uint8List> Function() retry,
  }) async {
    if (res.statusCode == 401 && authed && await _tryRefresh()) {
      return retry();
    }
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return res.bodyBytes;
    }
    throw _errorFromResponse(res);
  }

  ApiError _errorFromResponse(http.Response res) {
    // Le chemin d'erreur est justement celui où le corps a le plus de chances
    // de ne pas être du JSON : 502/503 d'un reverse proxy, 429 d'un pare-feu,
    // page d'un portail captif. Ne jamais laisser remonter une FormatException.
    final body = _tryDecodeJson(res.body);
    final error = body is Map<String, dynamic> && body['error'] is Map
        ? body['error'] as Map
        : null;
    final code = error?['code']?.toString();
    final message = error?['message']?.toString();
    final details = error?['details'];
    return ApiError(
      res.statusCode,
      code != null && code.isNotEmpty ? code : 'UNKNOWN',
      message != null && message.isNotEmpty
          ? message
          : _fallbackMessage(res.statusCode),
      details is Map<String, dynamic> && details.isNotEmpty ? details : null,
    );
  }

  /// Message en français quand le serveur (ou l'intermédiaire) n'en fournit pas.
  static String _fallbackMessage(int status) {
    switch (status) {
      case 408:
        return 'Le serveur a mis trop de temps à répondre — réessayez.';
      case 429:
        return 'Trop de requêtes — réessayez dans un instant.';
      case 502:
      case 503:
      case 504:
        return 'Service momentanément indisponible — réessayez plus tard '
            '(HTTP $status).';
      default:
        if (status >= 500) return 'Erreur du serveur (HTTP $status).';
        return 'Requête refusée par le serveur (HTTP $status).';
    }
  }

  Future<bool> _tryRefresh() async {
    final r = refreshToken;
    if (r == null) return false;
    try {
      final res = await _withTimeout(
        http.post(
          Uri.parse('$baseUrl/auth/refresh'),
          headers: {'content-type': 'application/json'},
          body: jsonEncode({'refresh_token': r, 'device_id': deviceId}),
        ),
        readTimeout,
      );
      if (res.statusCode != 200) return false;
      final body = _tryDecodeJson(res.body);
      if (body is! Map<String, dynamic>) return false;
      final data = body['data'] as Map<String, dynamic>?;
      final tokens = data?['tokens'] as Map<String, dynamic>?;
      if (tokens == null) return false;
      await storeTokens(tokens);
      return true;
    } catch (_) {
      return false;
    }
  }
}

class ApiError implements Exception {
  final int status;
  final String code;
  final String message;

  /// Détail par champ renvoyé avec `VALIDATION_FAILED` :
  /// `{ "referent_phone": ["The referent phone has already been taken."] }`.
  /// C'est là que se trouve l'information utile — [message] n'est que le
  /// générique « Les données envoyées sont invalides. ».
  final Map<String, dynamic>? details;
  ApiError(this.status, this.code, this.message, [this.details]);
  @override
  String toString() => 'ApiError($status $code): $message';
}

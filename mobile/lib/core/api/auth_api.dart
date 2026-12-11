import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_client.dart';

class AuthApi {
  AuthApi(this._client);
  final ApiClient _client;

  /// Fetch public platform settings (no auth required).
  /// Returns otp_mode: 'stub' | 'twilio' | 'email' — 'email' quand le réglage
  /// est absent ou injoignable, l'e-mail étant le canal de base.
  static Future<String> fetchOtpMode() async {
    final prefs = await SharedPreferences.getInstance();
    final baseUrl = ApiClient.resolveBaseUrl(prefs);
    final uri = Uri.parse('$baseUrl/admin/settings/public');
    final res = await http.get(uri);
    if (res.statusCode == 200) {
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final data = body['data'] as Map<String, dynamic>;
      return (data['otp_mode'] as String?) ?? 'email';
    }
    return 'email'; // fallback
  }

  /// Demande un code à usage unique. L'identifiant est l'adresse ou le
  /// numéro, les deux acceptés par le backend ; la réponse est identique que
  /// le compte existe ou non, pour ne pas permettre d'énumération.
  Future<void> sendOtp({
    String? phone,
    String? email,
    String purpose = 'login',
  }) async {
    final identifiant = (email ?? phone ?? '').trim();
    if (identifiant.isEmpty) {
      throw ArgumentError('sendOtp requires phone or email');
    }
    await _client.post(
      '/auth/otp/request',
      {'identifiant': identifiant},
      authed: false,
    );
  }

  Future<AuthSession> verifyOtp({
    String? phone,
    String? email,
    required String code,
    String purpose = 'login',
  }) async {
    final identifiant = (email ?? phone ?? '').trim();
    if (identifiant.isEmpty) {
      throw ArgumentError('verifyOtp requires phone or email');
    }
    final res = await _client.post(
      '/auth/otp/verify',
      {
        'identifiant': identifiant,
        'code': code,
        'device_id': _client.deviceId,
      },
      authed: false,
    );
    final data = res['data'] as Map<String, dynamic>;
    await _persistSession(data);
    return AuthSession.fromLoginData(data);
  }

  /// Connexion par e-mail et mot de passe. Le backend ne propose plus de
  /// connexion numéro + mot de passe : un numéro se connecte par code OTP.
  Future<AuthSession> passwordLogin({
    String? phone,
    String? email,
    required String password,
  }) async {
    assert(
      (phone != null) != (email != null),
      'passwordLogin requires exactly one of phone or email',
    );
    final address = email?.trim() ?? '';
    if (address.isEmpty) {
      throw ApiError(
        400,
        'UNSUPPORTED_IDENTIFIER',
        'La connexion par numéro et mot de passe n\'est plus proposée — '
            'demandez un code à usage unique, ou connectez-vous par e-mail.',
      );
    }
    final res = await _client.post(
      '/auth/login',
      {
        'email': address,
        'password': password,
        'device_id': _client.deviceId,
      },
      authed: false,
    );
    final data = res['data'] as Map<String, dynamic>;
    await _persistSession(data);
    return AuthSession.fromLoginData(data);
  }

  Future<AuthSession?> me() async {
    if (_client.accessToken == null) return null;
    try {
      final res = await _client.get('/auth/me');
      final data = res['data'] as Map<String, dynamic>;
      return AuthSession.fromLoginData(data);
    } on ApiError {
      return null;
    }
  }

  Future<void> logout() async {
    try {
      final refresh = _client.refreshToken;
      await _client.post(
        '/auth/logout',
        {if (refresh != null) 'refresh_token': refresh},
      );
    } catch (_) {
      // best-effort
    }
    await _client.clearSession();
  }

  /// Finalise l'onboarding : nouveau mot de passe, profil (prénom, nom,
  /// signature), consentement RGPD. L'ordre est imposé par le serveur :
  /// tant que `password_reset_required` est levé, l'API refuse tout sauf le
  /// changement de mot de passe (EnsurePasswordReset) — le profil passe donc
  /// après. Le changement révoque les anciennes sessions, mais il renvoie le
  /// nouveau couple de jetons, stocké aussitôt pour les appels suivants.
  Future<void> completeOnboarding({
    String? nom,
    String? prenom,
    String? signatureNumerisee,
    String? password,
    required bool rgpdConsent,
  }) async {
    final newPassword = password?.trim() ?? '';
    if (newPassword.isNotEmpty) {
      final res = await _client.post('/auth/change-password', {
        'nouveau_mot_de_passe': newPassword,
      });
      final tokens = (res['data'] as Map?)?['tokens'] as Map?;
      if (tokens != null) {
        await _client.storeTokens(tokens.cast<String, dynamic>());
      }
    }
    final profile = <String, dynamic>{
      if (prenom != null && prenom.isNotEmpty) 'first_name': prenom,
      if (nom != null && nom.isNotEmpty) 'last_name': nom,
      if (signatureNumerisee != null && signatureNumerisee.isNotEmpty)
        'digitised_signature': signatureNumerisee,
    };
    if (profile.isNotEmpty) {
      await _client.patch('/auth/profile', profile);
    }
    if (rgpdConsent) {
      await _client.put('/gdpr/consent', {'accepted': true});
    }
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final res = await _client.post('/auth/change-password', {
      'mot_de_passe_actuel': currentPassword,
      'nouveau_mot_de_passe': newPassword,
    });
    // Toutes les sessions sont révoquées : on persiste le nouveau couple.
    final tokens = (res['data'] as Map?)?['tokens'] as Map?;
    if (tokens != null) {
      await _client.storeTokens(tokens.cast<String, dynamic>());
    }
  }

  Future<void> updateProfile({
    String? nom,
    String? prenom,
    String? email,
    String? phone,
  }) async {
    // L'API ne modifie ici que le nom et le prénom : l'adresse se change par
    // un flux à confirmation et le numéro n'est pas modifiable en self-service.
    await _client.patch('/auth/profile', {
      if (prenom != null && prenom.isNotEmpty) 'first_name': prenom,
      if (nom != null && nom.isNotEmpty) 'last_name': nom,
    });
  }

  /// Enregistre le couple de jetons et l'identité renvoyés par les parcours
  /// de connexion (mot de passe comme OTP, qui partagent la même réponse).
  Future<void> _persistSession(Map<String, dynamic> data) async {
    final user =
        (data['user'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
    final tokens = (data['tokens'] as Map?)?.cast<String, dynamic>() ??
        <String, dynamic>{};
    await _client.setSession(
      accessToken: tokens['access_token'] as String? ?? '',
      refreshToken: tokens['refresh_token'] as String? ?? '',
      userId: user['id'] as String? ?? '',
      role: (data['role'] ?? user['role'] ?? 'employee') as String,
      tenantId: user['tenant_id'] as String?,
    );
  }
}

class AuthSession {
  final String userId;
  final String phone;
  final String role;
  final String? tenantId;
  final String prenom;
  final String nom;
  final String? email;
  final String status;
  final bool passwordResetRequired;

  const AuthSession({
    required this.userId,
    required this.phone,
    required this.role,
    required this.tenantId,
    required this.prenom,
    required this.nom,
    this.email,
    required this.status,
    required this.passwordResetRequired,
  });

  /// Construit la session depuis la réponse partagée de login et OTP :
  /// `data.user`, `data.role`, `data.password_reset_required`, `data.tokens`.
  static AuthSession fromLoginData(Map<String, dynamic> data) {
    final user = (data['user'] as Map?)?.cast<String, dynamic>() ??
        <String, dynamic>{};
    final flag = data['password_reset_required'];
    return AuthSession(
      userId: (user['id'] ?? '') as String,
      phone: (user['phone'] ?? '') as String,
      role: (user['role'] ?? data['role'] ?? 'employee') as String,
      tenantId: user['tenant_id'] as String?,
      prenom: (user['first_name'] ?? '') as String,
      nom: (user['last_name'] ?? '') as String,
      email: user['email'] as String?,
      status: _mapStatus(user['status'] as String?),
      passwordResetRequired: flag is bool
          ? flag
          : (user['password_reset_required'] as bool? ?? false),
    );
  }

  /// Le backend anglais (active/invited/inactive) vers le vocabulaire UI
  /// historique du mobile (actif/invitation/inactif).
  static String _mapStatus(String? status) {
    switch (status) {
      case 'active':
        return 'actif';
      case 'invited':
        return 'invitation';
      case 'inactive':
        return 'inactif';
      default:
        return status ?? 'actif';
    }
  }

  String get displayName => '$prenom $nom'.trim();

  bool get needsOnboarding =>
      status == 'invitation' || passwordResetRequired;
}

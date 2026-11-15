import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_providers.dart';
import '../models/user_role.dart';
import '../services/session_manager.dart';

class AuthSessionState {
  final UserRole? role;
  final String? remoteRole;
  final String? phone;
  final String? userId;
  final String? tenantId;
  final String? displayName;
  final String? email;
  final String status;
  final bool passwordResetRequired;
  final bool authenticated;

  const AuthSessionState({
    this.role,
    this.remoteRole,
    this.phone,
    this.userId,
    this.tenantId,
    this.displayName,
    this.email,
    this.status = 'actif',
    this.passwordResetRequired = false,
    this.authenticated = false,
  });

  bool get needsOnboarding => status == 'invitation' || passwordResetRequired;
}

class AuthController extends AsyncNotifier<AuthSessionState> {
  Timer? _inactivityTimer;

  /// Message shown to the user when the session expires due to inactivity.
  static String? expiredMessage;

  @override
  Future<AuthSessionState> build() async {
    _startInactivityTimer();
    ref.onDispose(_stopInactivityTimer);

    final api = await ref.read(authApiProvider.future);
    final session = await api.me();
    if (session != null) {
      return AuthSessionState(
        role: _mapRemoteRole(session.role),
        remoteRole: session.role,
        phone: session.phone,
        userId: session.userId,
        tenantId: session.tenantId,
        displayName: session.displayName,
        email: session.email,
        status: session.status,
        passwordResetRequired: session.passwordResetRequired,
        authenticated: true,
      );
    }
    return const AuthSessionState();
  }

  void _startInactivityTimer() {
    _inactivityTimer?.cancel();
    _inactivityTimer = Timer.periodic(
      const Duration(seconds: 60),
      (_) => checkInactivity(),
    );
  }

  void _stopInactivityTimer() {
    _inactivityTimer?.cancel();
    _inactivityTimer = null;
  }

  /// Checks whether the session has been inactive too long and logs out.
  void checkInactivity() {
    final session = state.whenOrNull(data: (s) => s);
    if (session == null || !session.authenticated) return;

    SessionManager.instance.checkAndHandleExpiry(() {
      expiredMessage = 'Session expirée';
      logout();
    });
  }

  /// Email + password login. A [phone] identifier is rejected by the API
  /// layer with a clear message : phone numbers log in with an OTP code.
  /// Lets `ApiError` bubble up to the caller so the UI can display the
  /// backend error message (e.g. INVALID_CREDENTIALS).
  Future<AuthSessionState> loginWithPassword({
    String? phone,
    String? email,
    required String password,
  }) async {
    final api = await ref.read(authApiProvider.future);
    final session = await api.passwordLogin(
      phone: phone,
      email: email,
      password: password,
    );
    final next = AuthSessionState(
      role: _mapRemoteRole(session.role),
      remoteRole: session.role,
      phone: session.phone,
      userId: session.userId,
      tenantId: session.tenantId,
      displayName: session.displayName,
      email: session.email,
      status: session.status,
      passwordResetRequired: session.passwordResetRequired,
      authenticated: true,
    );
    state = AsyncData(next);
    return next;
  }

  Future<void> sendOtp({
    String? phone,
    String? email,
    String purpose = 'login',
  }) async {
    final api = await ref.read(authApiProvider.future);
    await api.sendOtp(phone: phone, email: email, purpose: purpose);
  }

  Future<AuthSessionState> verifyOtp({
    String? phone,
    String? email,
    required String code,
    String purpose = 'login',
  }) async {
    final api = await ref.read(authApiProvider.future);
    final session = await api.verifyOtp(
      phone: phone,
      email: email,
      code: code,
      purpose: purpose,
    );
    final next = AuthSessionState(
      role: _mapRemoteRole(session.role),
      remoteRole: session.role,
      phone: session.phone,
      userId: session.userId,
      tenantId: session.tenantId,
      displayName: session.displayName,
      email: session.email,
      status: session.status,
      passwordResetRequired: session.passwordResetRequired,
      authenticated: true,
    );
    state = AsyncData(next);
    return next;
  }

  Future<void> logout() async {
    try {
      final api = await ref.read(authApiProvider.future);
      await api.logout();
    } catch (_) {
      // best effort
    }
    state = const AsyncData(AuthSessionState());
  }

  /// Recharge la session depuis le serveur (après onboarding par ex.).
  Future<void> refreshSession() async {
    final api = await ref.read(authApiProvider.future);
    final session = await api.me();
    if (session != null) {
      state = AsyncData(
        AuthSessionState(
          role: _mapRemoteRole(session.role),
          remoteRole: session.role,
          phone: session.phone,
          userId: session.userId,
          tenantId: session.tenantId,
          displayName: session.displayName,
          email: session.email,
          status: session.status,
          passwordResetRequired: session.passwordResetRequired,
          authenticated: true,
        ),
      );
    }
  }
}

UserRole _mapRemoteRole(String s) {
  switch (s) {
    case 'employee':
      return UserRole.employee;
    case 'tenant_admin':
    case 'tenant_manager':
      return UserRole.admin;
    case 'super_admin':
      return UserRole.superadmin;
    default:
      return UserRole.employee;
  }
}

final authProvider = AsyncNotifierProvider<AuthController, AuthSessionState>(
  AuthController.new,
);

/// Backwards-compat: many widgets read `session.role` / `session.phone`. Keeping
/// the `AuthSession` typedef so the existing call sites compile unchanged.
typedef AuthSession = AuthSessionState;

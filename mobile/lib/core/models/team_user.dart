/// Compte utilisateur tel que renvoyé par `GET /tenant/team`. Pour un super
/// admin, la même route liste tous les comptes de tous les tenants et
/// eager-charge la relation `tenant`.
class TeamUser {
  final String id;
  final String? phone;
  final String role;
  final String? tenantId;
  final String status;
  final String lastName;
  final String firstName;
  final String fullName;
  final String? email;
  final bool passwordResetRequired;
  final DateTime? lastLoginAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final TeamUserTenant? tenant;

  const TeamUser({
    required this.id,
    this.phone,
    required this.role,
    this.tenantId,
    required this.status,
    required this.lastName,
    required this.firstName,
    required this.fullName,
    this.email,
    this.passwordResetRequired = false,
    this.lastLoginAt,
    this.createdAt,
    this.updatedAt,
    this.tenant,
  });

  /// Nom du tenant rattaché, quand la relation est chargée — jamais inventé.
  String? get tenantName => tenant?.name;

  factory TeamUser.fromJson(Map<String, dynamic> j) {
    final tenantMap = (j['tenant'] as Map?)?.cast<String, dynamic>();
    return TeamUser(
      id: (j['id'] as String?) ?? '',
      phone: j['phone'] as String?,
      role: (j['role'] as String?) ?? 'employee',
      tenantId: j['tenant_id'] as String?,
      status: (j['status'] as String?) ?? 'active',
      lastName: (j['last_name'] as String?) ?? '',
      firstName: (j['first_name'] as String?) ?? '',
      fullName: (j['full_name'] as String?) ?? '',
      email: j['email'] as String?,
      passwordResetRequired: (j['password_reset_required'] as bool?) ?? false,
      lastLoginAt: _parseDate(j['last_login_at']),
      createdAt: _parseDate(j['created_at']),
      updatedAt: _parseDate(j['updated_at']),
      tenant: tenantMap != null ? TeamUserTenant.fromJson(tenantMap) : null,
    );
  }

  static DateTime? _parseDate(dynamic raw) =>
      raw is String && raw.isNotEmpty ? DateTime.tryParse(raw) : null;
}

/// Relation `tenant` eager-chargée par la liste (`id`, `code`, `name`).
class TeamUserTenant {
  final String id;
  final String code;
  final String name;

  const TeamUserTenant({
    required this.id,
    required this.code,
    required this.name,
  });

  factory TeamUserTenant.fromJson(Map<String, dynamic> j) => TeamUserTenant(
    id: (j['id'] as String?) ?? '',
    code: (j['code'] as String?) ?? '',
    name: (j['name'] as String?) ?? '',
  );
}

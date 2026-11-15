/// Entrée du journal d'audit (`GET /admin/audit`). Les champs `actor_*` sont
/// dédoublonnés en colonnes à la racine ; la relation `actor` (utilisateur
/// complet) n'est chargée que par `GET /admin/audit/{id}`.
class AuditLog {
  final String id;
  final String action;
  final String? actorId;
  final String? actorRole;
  final String? tenantId;
  final String? targetType;
  final String? targetId;
  final String? ip;
  final String? impersonatedBy;
  final DateTime createdAt;
  final AuditActor? actor;

  const AuditLog({
    required this.id,
    required this.action,
    this.actorId,
    this.actorRole,
    this.tenantId,
    this.targetType,
    this.targetId,
    this.ip,
    this.impersonatedBy,
    required this.createdAt,
    this.actor,
  });

  factory AuditLog.fromJson(Map<String, dynamic> j) {
    final actorMap = (j['actor'] as Map?)?.cast<String, dynamic>();
    final createdRaw = j['created_at'];
    return AuditLog(
      id: (j['id'] as String?) ?? '',
      action: (j['action'] as String?) ?? '',
      actorId: j['actor_id'] as String?,
      actorRole: j['actor_role'] as String?,
      tenantId: j['tenant_id'] as String?,
      targetType: j['target_type'] as String?,
      targetId: j['target_id'] as String?,
      ip: j['ip'] as String?,
      impersonatedBy: j['impersonated_by'] as String?,
      // `created_at` est porté par toute ligne d'audit ; un repli à l'origine
      // ne peut se produire que sur une réponse corrompue.
      createdAt: createdRaw is String && createdRaw.isNotEmpty
          ? (DateTime.tryParse(createdRaw) ??
                DateTime.fromMillisecondsSinceEpoch(0))
          : DateTime.fromMillisecondsSinceEpoch(0),
      actor: actorMap != null ? AuditActor.fromJson(actorMap) : null,
    );
  }
}

/// Auteur d'une entrée d'audit (relation `actor`, présente sur la fiche
/// détail uniquement).
class AuditActor {
  final String id;
  final String firstName;
  final String lastName;
  final String fullName;
  final String? email;
  final String role;
  final String status;

  const AuditActor({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.fullName,
    this.email,
    required this.role,
    required this.status,
  });

  factory AuditActor.fromJson(Map<String, dynamic> j) => AuditActor(
    id: (j['id'] as String?) ?? '',
    firstName: (j['first_name'] as String?) ?? '',
    lastName: (j['last_name'] as String?) ?? '',
    fullName: (j['full_name'] as String?) ?? '',
    email: j['email'] as String?,
    role: (j['role'] as String?) ?? '',
    status: (j['status'] as String?) ?? '',
  );
}

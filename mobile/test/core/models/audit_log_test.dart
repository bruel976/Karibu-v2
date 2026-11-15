import 'package:flutter_test/flutter_test.dart';

import 'package:karibu_dagoni/core/models/audit_log.dart';

/// Ligne type de `GET /admin/audit` : les champs `actor_*` sont dédoublonnés
/// en colonnes, la relation `actor` n'existe que sur la fiche détail.
Map<String, dynamic> auditLogJson() => {
  'id': 'a1b2c3d4-e5f6-4708-8091-a2b3c4d5e6f7',
  'action': 'user.created',
  'actor_id': '9f1c2a3b-4d5e-6f70-8091-a2b3c4d5e6f7',
  'actor_role': 'super_admin',
  'tenant_id': '7a8b9c0d-1e2f-3041-92a3-b4c5d6e7f809',
  'target_type': 'user',
  'target_id': '8e2f3a4b-5c6d-4e70-8091-a2b3c4d5e6f7',
  'ip': '41.242.255.12',
  'impersonated_by': null,
  'created_at': '2026-09-28T08:15:30.000000Z',
};

void main() {
  group('AuditLog.fromJson — ligne de liste', () {
    test('tous les champs sont lus, actor absent', () {
      final log = AuditLog.fromJson(auditLogJson());
      expect(log.id, 'a1b2c3d4-e5f6-4708-8091-a2b3c4d5e6f7');
      expect(log.action, 'user.created');
      expect(log.actorId, '9f1c2a3b-4d5e-6f70-8091-a2b3c4d5e6f7');
      expect(log.actorRole, 'super_admin');
      expect(log.tenantId, '7a8b9c0d-1e2f-3041-92a3-b4c5d6e7f809');
      expect(log.targetType, 'user');
      expect(log.targetId, '8e2f3a4b-5c6d-4e70-8091-a2b3c4d5e6f7');
      expect(log.ip, '41.242.255.12');
      expect(log.impersonatedBy, isNull);
      expect(log.createdAt, DateTime.parse('2026-09-28T08:15:30.000000Z'));
      expect(log.actor, isNull);
    });

    test('champs nuls (action système) : aucun plantage', () {
      final log = AuditLog.fromJson({
        'id': 'b2c3d4e5-f6a7-4809-8091-a2b3c4d5e6f7',
        'action': 'subscription.renewed',
        'actor_id': null,
        'actor_role': null,
        'tenant_id': null,
        'target_type': null,
        'target_id': null,
        'ip': null,
        'impersonated_by': null,
        'created_at': '2026-09-29T00:05:00.000000Z',
      });
      expect(log.actorId, isNull);
      expect(log.actorRole, isNull);
      expect(log.tenantId, isNull);
      expect(log.targetType, isNull);
      expect(log.targetId, isNull);
      expect(log.ip, isNull);
      expect(log.actor, isNull);
    });
  });

  group('AuditLog.fromJson — fiche détail', () {
    test('la relation actor est parsée quand la clé est présente', () {
      final json = auditLogJson()
        ..['actor'] = {
          'id': '9f1c2a3b-4d5e-6f70-8091-a2b3c4d5e6f7',
          'first_name': 'Amina',
          'last_name': 'Saïd',
          'full_name': 'Amina Saïd',
          'email': 'amina@karibu.yt',
          'role': 'super_admin',
          'status': 'active',
        };
      final log = AuditLog.fromJson(json);
      expect(log.actor, isNotNull);
      expect(log.actor!.id, '9f1c2a3b-4d5e-6f70-8091-a2b3c4d5e6f7');
      expect(log.actor!.firstName, 'Amina');
      expect(log.actor!.lastName, 'Saïd');
      expect(log.actor!.fullName, 'Amina Saïd');
      expect(log.actor!.email, 'amina@karibu.yt');
      expect(log.actor!.role, 'super_admin');
      expect(log.actor!.status, 'active');
    });
  });
}

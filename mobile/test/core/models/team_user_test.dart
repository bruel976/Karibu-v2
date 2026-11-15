import 'package:flutter_test/flutter_test.dart';

import 'package:karibu_dagoni/core/models/team_user.dart';

/// Réponse type de `GET /tenant/team` pour un super admin : le compte porte
/// son `tenant_id` et la relation `tenant` eager-chargée.
Map<String, dynamic> teamUserJson() => {
  'id': '9f1c2a3b-4d5e-6f70-8091-a2b3c4d5e6f7',
  'phone': '0639112233',
  'role': 'tenant_admin',
  'tenant_id': '7a8b9c0d-1e2f-3041-92a3-b4c5d6e7f809',
  'status': 'active',
  'last_name': 'Dupont',
  'first_name': 'Jean',
  'full_name': 'Jean Dupont',
  'email': 'jean.dupont@example.com',
  'password_reset_required': false,
  'last_login_at': '2026-09-28T08:15:30.000000Z',
  'created_at': '2026-01-05T10:00:00.000000Z',
  'updated_at': '2026-09-28T08:15:30.000000Z',
  'tenant': {
    'id': '7a8b9c0d-1e2f-3041-92a3-b4c5d6e7f809',
    'code': 'MLEZI',
    'name': 'Association Mlezi',
  },
};

void main() {
  group('TeamUser.fromJson — compte complet', () {
    test('tous les champs sont lus, y compris le tenant imbriqué', () {
      final u = TeamUser.fromJson(teamUserJson());
      expect(u.id, '9f1c2a3b-4d5e-6f70-8091-a2b3c4d5e6f7');
      expect(u.phone, '0639112233');
      expect(u.role, 'tenant_admin');
      expect(u.tenantId, '7a8b9c0d-1e2f-3041-92a3-b4c5d6e7f809');
      expect(u.status, 'active');
      expect(u.lastName, 'Dupont');
      expect(u.firstName, 'Jean');
      expect(u.fullName, 'Jean Dupont');
      expect(u.email, 'jean.dupont@example.com');
      expect(u.passwordResetRequired, isFalse);
      expect(u.lastLoginAt, DateTime.parse('2026-09-28T08:15:30.000000Z'));
      expect(u.createdAt, DateTime.parse('2026-01-05T10:00:00.000000Z'));
      expect(u.updatedAt, DateTime.parse('2026-09-28T08:15:30.000000Z'));
      expect(u.tenant, isNotNull);
      expect(u.tenant!.id, '7a8b9c0d-1e2f-3041-92a3-b4c5d6e7f809');
      expect(u.tenant!.code, 'MLEZI');
      expect(u.tenant!.name, 'Association Mlezi');
      expect(u.tenantName, 'Association Mlezi');
    });
  });

  group('TeamUser.fromJson — compte sans tenant', () {
    test('super admin : tenant absent, tenantName null, jamais inventé', () {
      final json = teamUserJson()
        ..['role'] = 'super_admin'
        ..['tenant_id'] = null
        ..remove('tenant');
      final u = TeamUser.fromJson(json);
      expect(u.role, 'super_admin');
      expect(u.tenantId, isNull);
      expect(u.tenant, isNull);
      expect(u.tenantName, isNull);
    });

    test('champs manquants : repli vide, pas de plantage', () {
      final u = TeamUser.fromJson({'id': 'u1'});
      expect(u.id, 'u1');
      expect(u.phone, isNull);
      expect(u.role, 'employee');
      expect(u.tenantId, isNull);
      expect(u.status, 'active');
      expect(u.lastName, isEmpty);
      expect(u.firstName, isEmpty);
      expect(u.fullName, isEmpty);
      expect(u.email, isNull);
      expect(u.passwordResetRequired, isFalse);
      expect(u.lastLoginAt, isNull);
      expect(u.createdAt, isNull);
      expect(u.updatedAt, isNull);
      expect(u.tenant, isNull);
    });

    test('dates illisibles : null plutôt qu\'une exception', () {
      final json = teamUserJson()
        ..['last_login_at'] = 'pas-une-date'
        ..['created_at'] = null;
      final u = TeamUser.fromJson(json);
      expect(u.lastLoginAt, isNull);
      expect(u.createdAt, isNull);
    });
  });
}

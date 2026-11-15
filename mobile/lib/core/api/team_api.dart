import '../models/team_member.dart';
import 'api_client.dart';

/// API équipe du tenant (`/tenant/team`). L'API parle snake_case anglais
/// (`last_name`, `phone`, `status: active|inactive|invited`) : cette couche
/// traduit les clés françaises encore employées par l'UI et mappe les statuts
/// vers le vocabulaire français, pour garder les signatures publiques stables.
class TeamApi {
  TeamApi(this._client);
  final ApiClient _client;

  Future<List<TeamMember>> listMembers() async {
    final res = await _client.get('/tenant/team', query: {'per_page': '200'});
    final list =
        (res['data'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    return list.map(_parseTeamMember).toList();
  }

  /// Crée un compte de gestion du tenant. L'e-mail est désormais obligatoire
  /// côté API : c'est le canal d'invitation et des codes OTP. Le rôle envoyé
  /// est `tenant_admin` — l'ancien `tenant_manager` a fusionné dedans
  /// (User::ROLES ne connaît plus que super_admin / tenant_admin / employee).
  Future<TeamMember> createMember({
    required String nom,
    required String prenom,
    required String telephone,
    required String email,
  }) async {
    final res = await _client.post('/tenant/team', {
      'last_name': nom,
      'first_name': prenom,
      'phone': telephone,
      'email': email,
      'role': 'tenant_admin',
    });
    final data = (res['data'] as Map<String, dynamic>?) ?? const {};
    return _parseTeamMember(data);
  }

  Future<TeamMember> updateMember(String id, Map<String, dynamic> patch) async {
    final res = await _client.patch('/tenant/team/$id', translateUserPatch(patch));
    final data = (res['data'] as Map<String, dynamic>?) ?? const {};
    return _parseTeamMember(data);
  }

  /// Retire un compte : DELETE le désactive (`status -> inactive`), ses
  /// pointages passés restent lisibles. La suppression définitive
  /// (`DELETE /tenant/team/{id}/hard`) n'est pas exposée côté mobile.
  Future<void> deleteMember(String id) async {
    await _client.delete('/tenant/team/$id');
  }
}

/// Traduit un patch utilisateur issu de l'UI (clés françaises `nom`,
/// `prenom`, `telephone`, statuts `actif`/`inactif`, rôle `tenant_manager`)
/// vers les clés réelles de la validation Laravel. Les clés déjà réelles
/// passent telles quelles, le sous-objet `paie` est étalé en champs
/// `payroll_*` (déjà dans la forme API).
Map<String, dynamic> translateUserPatch(Map<String, dynamic> patch) {
  const keys = {'nom': 'last_name', 'prenom': 'first_name', 'telephone': 'phone'};
  final out = <String, dynamic>{};
  patch.forEach((key, value) {
    if (key == 'paie' && value is Map) {
      out.addAll(value.cast<String, dynamic>());
      return;
    }
    final target = keys[key] ?? key;
    if (target == 'status') {
      out[target] = value == 'inactif'
          ? 'inactive'
          : value == 'actif'
              ? 'active'
              : value;
      return;
    }
    if (target == 'role' && value is String) {
      out[target] = translateUserRole(value);
      return;
    }
    out[target] = value;
  });
  return out;
}

/// Rôle réel à envoyer à l'API : `tenant_manager` (ancienne API) a fusionné
/// dans `tenant_admin`, dont la matrice a repris ses droits.
String translateUserRole(String role) =>
    role == 'tenant_manager' ? 'tenant_admin' : role;

TeamMember _parseTeamMember(Map<String, dynamic> j) {
  final rawStatus = (j['status'] as String?) ?? 'active';
  final status = switch (rawStatus) {
    'inactive' => TeamMemberStatus.inactif,
    'invited' => TeamMemberStatus.invitation,
    _ => TeamMemberStatus.actif,
  };
  return TeamMember(
    id: (j['id'] as String?) ?? '',
    nom: (j['last_name'] as String?) ?? '',
    prenom: (j['first_name'] as String?) ?? '',
    telephone: (j['phone'] as String?) ?? '',
    email: j['email'] as String?,
    role: (j['role'] as String?) ?? 'tenant_admin',
    status: status,
    dateCreation: j['created_at'] as String?,
  );
}

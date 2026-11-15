import '../models/audit_log.dart';
import '../models/employee.dart';
import '../models/forfait.dart' show forfaitFallbackLabel;
import '../models/pointage.dart';
import '../models/team_user.dart';
import '../models/tenant.dart';
import 'api_client.dart';
import 'team_api.dart' show translateUserPatch, translateUserRole;

/// Admin-side API: tenant dashboard, tenant team (employees), settings,
/// options and subscription. Used by the admin sections of the mobile app.
class AdminApi {
  AdminApi(this._client);
  final ApiClient _client;

  /// Returns the raw `data` payload from `GET /tenant/dashboard` :
  /// `{ tenant: {id, name, status}, employees, team, beneficiaries,
  /// pointages_today, open_missions, minutes_this_month, expires_on,
  /// sessions: {total, completed}, anomalies, weekly_hours: [{day, hours}],
  /// weekly_sessions: [{day, completed, planned}], status_distribution,
  /// recent_sessions: [{employee, beneficiary, time, status, date}],
  /// team_today: [{name, area, state}] }`. The screen picks the fields it
  /// wants to render.
  Future<Map<String, dynamic>> getDashboard() async {
    final res = await _client.get('/tenant/dashboard');
    return (res['data'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
  }

  /// Lists the tenant's accounts (`GET /tenant/team`) : every role, field
  /// employees and admins alike. The Laravel payload carries no monthly-hours
  /// or last-check-in aggregates : `heuresMois` and `dernierPointage` stay
  /// null/empty until another source feeds them.
  Future<List<Employee>> listEmployees() async {
    final res = await _client.get('/tenant/team', query: {'per_page': '200'});
    final list =
        (res['data'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    return list.map(_parseEmployee).toList();
  }

  /// Lists pointages of the authenticated tenant. Supports the same filters
  /// the backend exposes on `GET /pointages`: `employee_id`, `beneficiary_id`,
  /// `status`, the civil-day range `du`/`au` ('YYYY-MM-DD') and `ouvertes`.
  /// The response is paginated; every page is fetched. List rows carry the
  /// light columns only — no signatures, photos or GPS accuracy — but the
  /// `anomalies` relation is embedded with its resolution fields (`status`,
  /// `resolution_note`…).
  Future<List<Pointage>> listPointages({
    String? du,
    String? au,
    String? status,
    String? employeeId,
    String? beneficiaryId,
    bool? ouvertes,
  }) async {
    final items = <Pointage>[];
    var page = 1;
    while (true) {
      final res = await _client.get(
        '/pointages',
        query: {
          if (du != null) 'du': du,
          if (au != null) 'au': au,
          if (status != null) 'status': status,
          if (employeeId != null) 'employee_id': employeeId,
          if (beneficiaryId != null) 'beneficiary_id': beneficiaryId,
          if (ouvertes != null) 'ouvertes': '$ouvertes',
          'per_page': '200',
          'page': '$page',
        },
      );
      final rows =
          (res['data'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
      items.addAll(rows.map(Pointage.fromJson));
      final meta = res['meta'] as Map<String, dynamic>?;
      final lastPage = (meta?['last_page'] as num?)?.toInt() ?? 1;
      if (page >= lastPage || rows.isEmpty) break;
      page++;
    }
    return items;
  }

  /// Fetches the current tenant settings (`GET /tenant/settings`) : the
  /// tenant record itself, with its `plan`, in snake_case
  /// (`signature_required`, `geolocation_required`, `sms_notifications`,
  /// `standard_start_time`, `late_threshold_minutes`, `expires_on`…).
  Future<Map<String, dynamic>> getTenantSettings() async {
    final res = await _client.get('/tenant/settings');
    return (res['data'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
  }

  /// Partially updates the tenant settings (`PATCH /tenant/settings`). The
  /// patch keys are the snake_case setting names (see [getTenantSettings]) ;
  /// forfait, statut, expiration et MRR relèvent de la plateforme et sont
  /// refusés ici.
  Future<Map<String, dynamic>> updateTenantSettings(
    Map<String, dynamic> patch,
  ) async {
    final res = await _client.patch('/tenant/settings', patch);
    return (res['data'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
  }

  /// Options effectives du forfait du tenant. `GET /tenant/options` ne renvoie
  /// QUE les slugs désactivés ; les options accordées se lisent dans la fiche
  /// du forfait courant (`GET /plans/{id}` → `options`). La réunion des deux
  /// donne la liste complète, marquée `enabled` hors slugs désactivés. Les
  /// libellés ne sont pas lisibles par un tenant_admin : le slug est
  /// humanisé, rien n'est inventé.
  Future<List<TenantOption>> getTenantOptions() async {
    final disabled = await _disabledOptionSlugs();
    List<String> granted = const [];
    try {
      final planId = await _currentPlanId();
      if (planId != null) granted = await _planOptionSlugs(planId);
    } catch (_) {
      // Forfait illisible : on retombe sur la seule liste des désactivées.
    }
    final slugs = <String>{...granted, ...disabled}.toList()..sort();
    return [
      for (final slug in slugs)
        TenantOption(
          slug: slug,
          label: forfaitFallbackLabel(slug),
          description: '',
          enabled: !disabled.contains(slug),
        ),
    ];
  }

  /// Active ou désactive une option du tenant. L'ancien `PATCH {slug,
  /// enabled}` n'existe plus : `POST /tenant/options {option_slug}` désactive,
  /// `DELETE /tenant/options/{slug}` réactive. Renvoie la liste rafraîchie.
  Future<List<TenantOption>> toggleTenantOption(
    String slug,
    bool enabled,
  ) async {
    if (enabled) {
      await _client.delete('/tenant/options/${Uri.encodeComponent(slug)}');
    } else {
      await _client.post('/tenant/options', {'option_slug': slug});
    }
    return getTenantOptions();
  }

  /// Slugs désactivés du tenant (`GET /tenant/options` → `data` est une liste
  /// de chaînes, pas d'objets).
  Future<List<String>> _disabledOptionSlugs() async {
    final res = await _client.get('/tenant/options');
    return (res['data'] as List?)?.cast<String>() ?? const [];
  }

  /// `plan_id` de l'abonnement courant du tenant (`GET /tenant/subscription`
  /// est paginée ; l'abonnement courant est le plus récent dont le statut est
  /// active, suspended ou expired — jamais terminated).
  Future<String?> _currentPlanId() async {
    final res = await _client.get('/tenant/subscription');
    final subs =
        (res['data'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    const vivants = {'active', 'suspended', 'expired'};
    for (final s in subs) {
      if (vivants.contains(s['status'])) return s['plan_id'] as String?;
    }
    return subs.isEmpty ? null : subs.first['plan_id'] as String?;
  }

  /// Options accordées par un forfait (`GET /plans/{id}` → `options`, liste
  /// de slugs).
  Future<List<String>> _planOptionSlugs(String planId) async {
    final res = await _client.get('/plans/${Uri.encodeComponent(planId)}');
    final data = (res['data'] as Map<String, dynamic>?) ?? const {};
    return (data['options'] as List?)?.cast<String>() ?? const [];
  }

  /// Abonnement courant du tenant (`GET /tenant/subscription`, paginé) croisé
  /// avec la grille des forfaits visibles (`GET /plans`).
  Future<MySubscription> getMySubscription() async {
    final subRes = await _client.get('/tenant/subscription');
    final subs =
        (subRes['data'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    const vivants = {'active', 'suspended', 'expired'};
    Map<String, dynamic>? current;
    for (final s in subs) {
      if (vivants.contains(s['status'])) {
        current = s;
        break;
      }
    }
    current ??= subs.isEmpty ? null : subs.first;

    final plansRes = await _client.get('/plans', query: {'per_page': '200'});
    final plans =
        (plansRes['data'] as List?)?.cast<Map<String, dynamic>>() ?? const [];

    final plan = (current?['plan'] as Map?)?.cast<String, dynamic>();
    final currentPlanId =
        (current?['plan_id'] as String?) ?? (plan?['id'] as String?);

    return MySubscription(
      subStatus: current?['status'] as String?,
      dateDebut: current?['starts_on'] as String?,
      dateFin: current?['ends_on'] as String?,
      currentForfait: plan != null ? CurrentForfait.fromJson(plan) : null,
      options: const [],
      dateExpiration: (current?['ends_on'] as String?) ?? '',
      tenantStatus: '',
      forfaits: [
        for (final p in plans)
          ForfaitComparison.fromJson({
            ...p,
            'isCurrent': p['id'] == currentPlanId,
          }),
      ],
    );
  }

  /// Creates a new account under the authenticated tenant (`POST /tenant/team`).
  /// The body speaks the real validation keys ; `paie` already carries the
  /// flat `payroll_*` fields. L'e-mail est requise par l'API à la création :
  /// l'UI l'exige avant d'appeler ici.
  Future<Employee> createEmployee({
    required String nom,
    required String prenom,
    required String telephone,
    String? email,
    String role = 'employee',
    Map<String, dynamic>? paie,
  }) async {
    final res = await _client.post('/tenant/team', {
      'last_name': nom,
      'first_name': prenom,
      'phone': telephone,
      if (email != null) 'email': email,
      'role': translateUserRole(role),
      if (paie != null && paie.isNotEmpty) ...paie,
    });
    final data = (res['data'] as Map<String, dynamic>?) ?? {};
    return _parseEmployee(data);
  }

  /// Partially updates an account (`PATCH /tenant/team/{id}`). Le patch vient
  /// de l'UI en clés françaises : il est traduit vers la forme réelle.
  Future<Employee> updateEmployee(String id, Map<String, dynamic> patch) async {
    final res = await _client.patch(
      '/tenant/team/$id',
      translateUserPatch(patch),
    );
    final data = (res['data'] as Map<String, dynamic>?) ?? {};
    return _parseEmployee(data);
  }

  /// Retire un compte : `DELETE /tenant/team/{id}` le désactive
  /// (`status -> inactive`), ses pointages et lignes de paie restent lisibles.
  Future<void> deleteEmployee(String id) async {
    await _client.delete('/tenant/team/$id');
  }
}

/// Represents a tenant option from the API.
class TenantOption {
  final String slug;
  final String label;
  final String description;
  final bool enabled;

  const TenantOption({
    required this.slug,
    required this.label,
    required this.description,
    required this.enabled,
  });
}

/// Forfait option label for comparison views.
class ForfaitOptionLabel {
  final String slug;
  final String label;
  const ForfaitOptionLabel({required this.slug, required this.label});
}

/// A forfait for comparison (`GET /plans`). La grille Laravel ne porte plus de
/// quotas : `maxEmployes` et `admins` restent à 0 (affichage « sans limite »),
/// et la liste ne détaille pas les options incluses (`options` vide).
class ForfaitComparison {
  final String id;
  final String nom;
  final int prix;
  final int maxEmployes;
  final int admins;
  final String description;
  final List<ForfaitOptionLabel> options;
  final bool isCurrent;

  const ForfaitComparison({
    required this.id,
    required this.nom,
    required this.prix,
    required this.maxEmployes,
    required this.admins,
    required this.description,
    required this.options,
    required this.isCurrent,
  });

  factory ForfaitComparison.fromJson(Map<String, dynamic> j) {
    return ForfaitComparison(
      id: (j['id'] as String?) ?? '',
      nom: (j['name'] as String?) ?? '',
      prix: _eurosToInt(j['monthly_price']),
      maxEmployes: 0,
      admins: 0,
      description: (j['description'] as String?) ?? '',
      options: const [],
      isCurrent: (j['isCurrent'] as bool?) ?? false,
    );
  }
}

/// Current forfait details (the `plan` relation of the current subscription).
class CurrentForfait {
  final String id;
  final String nom;
  final int prix;
  final int maxEmployes;
  final int admins;

  const CurrentForfait({
    required this.id,
    required this.nom,
    required this.prix,
    required this.maxEmployes,
    required this.admins,
  });

  factory CurrentForfait.fromJson(Map<String, dynamic> j) => CurrentForfait(
    id: (j['id'] as String?) ?? '',
    nom: (j['name'] as String?) ?? '',
    prix: _eurosToInt(j['monthly_price']),
    maxEmployes: 0,
    admins: 0,
  );
}

/// Full subscription info, recomposed from `GET /tenant/subscription` and
/// `GET /plans`. `tenantStatus` n'est pas porté par ces routes (le statut du
/// tenant se lit dans `GET /tenant/settings`) et reste vide ; `options` reste
/// vide (les options effectives vivent dans [AdminApi.getTenantOptions]).
class MySubscription {
  final String? subStatus;
  final String? dateDebut;
  final String? dateFin;
  final CurrentForfait? currentForfait;
  final List<TenantOption> options;
  final String dateExpiration;
  final String tenantStatus;
  final List<ForfaitComparison> forfaits;

  const MySubscription({
    this.subStatus,
    this.dateDebut,
    this.dateFin,
    this.currentForfait,
    required this.options,
    required this.dateExpiration,
    required this.tenantStatus,
    required this.forfaits,
  });
}

/// `monthly_price` / `mrr` sont sérialisés en chaînes décimales ("29.00") :
/// lecture numérique, arrondi pour l'affichage en euros entiers.
int _eurosToInt(dynamic raw) =>
    raw == null ? 0 : (num.tryParse('$raw') ?? 0).round();

/// Super-admin API: platform-level dashboard, tenant CRUD, analytics,
/// plans (forfaits), platform options and settings.
class SuperAdminApi {
  SuperAdminApi(this._client);
  final ApiClient _client;

  /// `GET /admin/dashboard` → `{ tenants: {total, active, trial, suspended},
  /// users, pointages_today, active_subscriptions, available_plans,
  /// new_tenants_this_month, mrr, arr, mrr_growth }` — l'argent est rendu en
  /// chaîne à deux décimales.
  Future<Map<String, dynamic>> getDashboard() async {
    final res = await _client.get('/admin/dashboard');
    return (res['data'] as Map<String, dynamic>?) ?? {};
  }

  Future<List<Tenant>> listTenants({int page = 1, int perPage = 50}) async {
    final res = await _client.get(
      '/admin/tenants',
      query: {'page': '$page', 'per_page': '$perPage'},
    );
    final list = (res['data'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    return list.map((j) => Tenant.fromJson(j)).toList();
  }

  Future<Map<String, dynamic>> createTenantRaw(
    Map<String, dynamic> body,
  ) async {
    final res = await _client.post('/admin/tenants', body);
    return (res['data'] as Map<String, dynamic>?) ?? {};
  }

  Future<void> deleteTenant(String id) async {
    await _client.delete('/admin/tenants/$id');
  }

  Future<Tenant> updateTenant(String id, Map<String, dynamic> patch) async {
    final res = await _client.patch('/admin/tenants/$id', patch);
    final data = (res['data'] as Map<String, dynamic>?) ?? {};
    return Tenant.fromJson(data);
  }

  /// Usurpe l'identité d'un administrateur du tenant. La réponse 201 porte
  /// `{ tenant, user, tokens }` où `tokens` ne contient qu'un `access_token`
  /// court (plus de `refresh_token`) : une session d'usurpation ne se
  /// prolonge pas, elle se redemande. Le mobile ne peut donc pas basculer de
  /// session proprement — cette route reste déclenchée à titre informatif.
  Future<Map<String, dynamic>> impersonateTenant(String id) async {
    final res = await _client.post('/admin/tenants/$id/impersonate', {});
    return (res['data'] as Map<String, dynamic>?) ?? {};
  }

  /// Historique du MRR. `GET /admin/analytics/mrr` renvoie un objet dont la
  /// série est `history: [{month, mrr}]` ; re-exposée ici en `[{mois, mrr}]`
  /// pour l'écran d'analytics.
  Future<List<Map<String, dynamic>>> getMrrSeries() async {
    final res = await _client.get('/admin/analytics/mrr');
    final data = (res['data'] as Map<String, dynamic>?) ?? const {};
    final history =
        (data['history'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    return [
      for (final h in history)
        {
          'mois': (h['month'] as String?) ?? '',
          'mrr': num.tryParse('${h['mrr'] ?? 0}') ?? 0,
        },
    ];
  }

  /// Répartition des abonnements actifs par forfait. L'ancienne route
  /// `/admin/analytics/forfait-distribution` n'existe plus :
  /// `GET /admin/analytics/plan-distribution` renvoie `{total, distribution:
  /// [{plan_id, plan, tenants, share, mrr}]}`, re-exposée ici en
  /// `[{forfait, label, count, mrr}]`.
  Future<List<Map<String, dynamic>>> getPlanDistribution() async {
    final res = await _client.get('/admin/analytics/plan-distribution');
    final data = (res['data'] as Map<String, dynamic>?) ?? const {};
    final rows =
        (data['distribution'] as List?)?.cast<Map<String, dynamic>>() ??
        const [];
    return [
      for (final r in rows)
        {
          'forfait': (r['plan_id'] as String?) ?? '',
          'label': (r['plan'] as String?) ?? '',
          'count': (r['tenants'] as num?) ?? 0,
          'mrr': num.tryParse('${r['mrr'] ?? 0}') ?? 0,
        },
    ];
  }

  /// Grille tarifaire (`GET /plans`, paginé). Pour un super admin, inclut les
  /// forfaits désactivés.
  Future<List<Map<String, dynamic>>> listPlans() async {
    final res = await _client.get('/plans', query: {'per_page': '200'});
    return (res['data'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
  }

  /// Crée un forfait (`POST /plans`) : `id` (slug requis à la création),
  /// `name`, `monthly_price` (numérique), `description`, `is_active`.
  Future<Map<String, dynamic>> createPlan(Map<String, dynamic> body) async {
    final res = await _client.post('/plans', body);
    return (res['data'] as Map<String, dynamic>?) ?? {};
  }

  /// Modifie un forfait (`PATCH /plans/{id}` — l'ancien PUT n'existe plus).
  Future<Map<String, dynamic>> updatePlan(
    String id,
    Map<String, dynamic> body,
  ) async {
    final res = await _client.patch('/plans/${Uri.encodeComponent(id)}', body);
    return (res['data'] as Map<String, dynamic>?) ?? {};
  }

  Future<void> deletePlan(String id) async {
    await _client.delete('/plans/${Uri.encodeComponent(id)}');
  }

  /// Retire un palier de la vente (`PATCH /plans/{id} {is_active: false}`) ;
  /// les tenants déjà abonnés ne sont pas affectés.
  Future<void> deactivatePlan(String id) async {
    await _client.patch('/plans/${Uri.encodeComponent(id)}', {
      'is_active': false,
    });
  }

  /// Catalogue des options de la plateforme (`GET /admin/platform-options`,
  /// paginé) : `{slug, name, description, is_active}`.
  Future<List<Map<String, dynamic>>> listPlatformOptions() async {
    final res = await _client.get(
      '/admin/platform-options',
      query: {'per_page': '200'},
    );
    return (res['data'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
  }

  /// Réglages de la plateforme (`GET /admin/settings`), secrets masqués :
  /// `{ otp_mode, smtp: {host, port, secure, user, password, from,
  /// configured}, twilio: {sid, auth_token, from, configured}, contact:
  /// {email, phone, location} }`.
  Future<Map<String, dynamic>> getSettings() async {
    final res = await _client.get('/admin/settings');
    return (res['data'] as Map<String, dynamic>?) ?? {};
  }

  /// Met à jour les réglages (`PUT /admin/settings`) : le corps est la forme
  /// masquée imbriquée `smtp` / `twilio` / `contact`, en patch partiel. Un
  /// secret renvoyé tel quel (puces `••••••••`) est ignoré par l'API.
  Future<Map<String, dynamic>> updateSettings(Map<String, dynamic> body) async {
    final res = await _client.put('/admin/settings', body);
    return (res['data'] as Map<String, dynamic>?) ?? {};
  }

  /// Tous les comptes de la plateforme (`GET /tenant/team`). La route est la
  /// même que celle du tenant admin ; pour un super admin elle renvoie tous
  /// les utilisateurs de tous les tenants, avec la relation `tenant` chargée.
  /// La réponse est paginée ; chaque page est récupérée.
  Future<List<TeamUser>> listAllUsers() async {
    final items = <TeamUser>[];
    var page = 1;
    while (true) {
      final res = await _client.get(
        '/tenant/team',
        query: {'per_page': '200', 'page': '$page'},
      );
      final rows =
          (res['data'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
      items.addAll(rows.map(TeamUser.fromJson));
      final meta = res['meta'] as Map<String, dynamic>?;
      final lastPage = (meta?['last_page'] as num?)?.toInt() ?? 1;
      if (page >= lastPage || rows.isEmpty) break;
      page++;
    }
    return items;
  }

  /// Crée un compte (`POST /tenant/team`). Le corps porte les clés réelles de
  /// validation : `tenant_id` requis pour tout rôle non super_admin, nul pour
  /// un super_admin ; `password` optionnel (min 10 employé / 12 admin).
  Future<TeamUser> createUser(Map<String, dynamic> body) async {
    final res = await _client.post('/tenant/team', body);
    final data = (res['data'] as Map<String, dynamic>?) ?? {};
    return TeamUser.fromJson(data);
  }

  /// Met à jour partiellement un compte (`PATCH /tenant/team/{id}`), mêmes
  /// clés que [createUser], toutes optionnelles.
  Future<TeamUser> updateUser(String userId, Map<String, dynamic> body) async {
    final res = await _client.patch('/tenant/team/$userId', body);
    final data = (res['data'] as Map<String, dynamic>?) ?? {};
    return TeamUser.fromJson(data);
  }

  /// Désactive un compte (`DELETE /tenant/team/{id}`, `status -> inactive`).
  /// Le serveur refuse (409 SELF_DELETION) la désactivation de son propre
  /// compte.
  Future<void> deactivateUser(String userId) async {
    await _client.delete('/tenant/team/$userId');
  }

  /// Journal d'audit de la plateforme (`GET /admin/audit`, super admin
  /// uniquement). `du` / `au` sont des chaînes déjà formatées
  /// (`YYYY-MM-DD HH:mm:ss`) : le formatage relève de la couche UI. Une page
  /// à la fois, avec la pagination du serveur.
  Future<AuditLogPage> listAuditLogs({
    int page = 1,
    int perPage = 25,
    String? action,
    String? targetType,
    String? du,
    String? au,
  }) async {
    final res = await _client.get(
      '/admin/audit',
      query: {
        'page': '$page',
        'per_page': '$perPage',
        if (action != null) 'action': action,
        if (targetType != null) 'target_type': targetType,
        if (du != null) 'du': du,
        if (au != null) 'au': au,
      },
    );
    final rows =
        (res['data'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    final meta = res['meta'] as Map<String, dynamic>?;
    return AuditLogPage(
      items: rows.map(AuditLog.fromJson).toList(),
      page: (meta?['page'] as num?)?.toInt() ?? page,
      lastPage: (meta?['last_page'] as num?)?.toInt() ?? 1,
      total: (meta?['total'] as num?)?.toInt() ?? rows.length,
    );
  }

  /// Fiche d'une entrée d'audit (`GET /admin/audit/{id}`) : mêmes champs que
  /// la liste plus la relation `actor` (utilisateur complet).
  Future<AuditLog> getAuditLog(String id) async {
    final res = await _client.get('/admin/audit/${Uri.encodeComponent(id)}');
    final data = (res['data'] as Map<String, dynamic>?) ?? {};
    return AuditLog.fromJson(data);
  }
}

/// Une page du journal d'audit (`GET /admin/audit`) : les entrées plus la
/// pagination du serveur, réexposée pour le contrôleur de pagination.
class AuditLogPage {
  final List<AuditLog> items;
  final int page;
  final int lastPage;
  final int total;

  const AuditLogPage({
    required this.items,
    required this.page,
    required this.lastPage,
    required this.total,
  });
}

Employee _parseEmployee(Map<String, dynamic> j) {
  // `invited` (compte créé, activation en attente) n'a pas d'équivalent dans
  // l'énum à deux états : il bascule sur `actif`.
  final status = (j['status'] as String?) == 'inactive'
      ? EmployeeStatus.inactif
      : EmployeeStatus.actif;
  return Employee(
    id: (j['id'] as String?) ?? '',
    nom: (j['last_name'] as String?) ?? '',
    prenom: (j['first_name'] as String?) ?? '',
    phone: (j['phone'] as String?) ?? '',
    email: (j['email'] as String?) ?? '',
    role: (j['role'] as String?) ?? 'employee',
    status: status,
    heuresMois: null,
    dernierPointage: '',
    paie: EmployeePaie.fromJson(j),
  );
}

enum TenantStatus { active, trial, suspended, cancelled }

extension TenantStatusX on TenantStatus {
  String get label => switch (this) {
        TenantStatus.active => 'Actif',
        TenantStatus.trial => 'Essai',
        TenantStatus.suspended => 'Suspendu',
        TenantStatus.cancelled => 'Résilié',
      };
}

class Contact {
  final String nom;
  final String email;
  final String telephone;
  const Contact({required this.nom, required this.email, required this.telephone});

  /// Construit le contact depuis la relation `contactUser` du tenant
  /// (`first_name` / `last_name` / `email` / `phone`). Absente de la liste
  /// admin (seul `GET /admin/tenants/{id}` la charge) : contact vide alors,
  /// jamais inventé.
  factory Contact.fromJson(Map<String, dynamic> j) {
    final first = (j['first_name'] as String?) ?? '';
    final last = (j['last_name'] as String?) ?? '';
    return Contact(
      nom: '$first $last'.trim(),
      email: (j['email'] as String?) ?? '',
      telephone: (j['phone'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'nom': nom,
        'email': email,
        'telephone': telephone,
      };
}

class Tenant {
  final String id;
  final String nom;
  final String siret;
  final String adresse;
  final Contact contact;

  /// Identifiant du forfait (`plan_id`), tel que renvoyé par l'API — chaîne libre.
  ///
  /// Le catalogue des forfaits vit en base (table `plans`) : le mobile ne
  /// connaît aucune liste fermée, donc aucun enum ici. La réponse tenant
  /// n'expose que cet identifiant (ni prix ni quotas) ; pour afficher un
  /// libellé ou un quota il faut le croiser avec `GET /plans` via
  /// `ForfaitCatalog`. Vide si l'API n'a pas renvoyé de forfait — jamais
  /// remplacé par une valeur par défaut, un repli silencieux réassignerait le
  /// tenant à un autre forfait.
  final String forfait;

  /// `null` quand la réponse ne le porte pas : la liste admin Laravel ne
  /// compte plus les employés par tenant. L'UI masque alors le compteur
  /// plutôt qu'elle n'affiche un faux zéro.
  final int? employesCount;
  final TenantStatus status;
  final String dateCreation;
  final String dateExpiration;
  final int mrr;

  const Tenant({
    required this.id,
    required this.nom,
    required this.siret,
    required this.adresse,
    required this.contact,
    required this.forfait,
    this.employesCount,
    required this.status,
    required this.dateCreation,
    required this.dateExpiration,
    required this.mrr,
  });

  factory Tenant.fromJson(Map<String, dynamic> j) {
    final contactMap =
        (j['contactUser'] as Map?)?.cast<String, dynamic>() ?? const {};
    final statusStr = (j['status'] as String?) ?? 'active';
    return Tenant(
      id: (j['id'] as String?) ?? '',
      nom: (j['name'] as String?) ?? '',
      siret: (j['siret'] as String?) ?? '',
      adresse: (j['address'] as String?) ?? '',
      contact: Contact.fromJson(contactMap),
      forfait: ((j['plan_id'] as String?) ?? '').trim(),
      status: TenantStatus.values.firstWhere(
        (s) => s.name == statusStr,
        orElse: () => TenantStatus.active,
      ),
      dateCreation: (j['created_at'] as String?) ?? '',
      dateExpiration: (j['expires_on'] as String?) ?? '',
      // `mrr` est sérialisé en chaîne décimale ("1234.00").
      mrr: (num.tryParse('${j['mrr'] ?? 0}') ?? 0).round(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': nom,
        'siret': siret,
        'address': adresse,
        'contactUser': contact.toJson(),
        'plan_id': forfait,
        'status': status.name,
        'created_at': dateCreation,
        'expires_on': dateExpiration,
        'mrr': mrr,
      };
}

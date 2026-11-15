enum EmployeeStatus { actif, inactif }

/// Sous-objet « paie » (phase 0) : champs de préparation à l'export vers un
/// logiciel de paie externe. Tous les champs sont optionnels. Le quota est
/// stocké en MINUTES côté API ; l'UI le saisit et l'affiche en heures.
class EmployeePaie {
  final String? matricule;
  final String? typeContrat; // temps_plein | temps_partiel
  final int? quotaMinutes;
  final String? quotaPeriode; // mensuel | hebdomadaire
  final String? etablissement;

  const EmployeePaie({
    this.matricule,
    this.typeContrat,
    this.quotaMinutes,
    this.quotaPeriode,
    this.etablissement,
  });

  bool get isEmpty =>
      matricule == null &&
      typeContrat == null &&
      quotaMinutes == null &&
      quotaPeriode == null &&
      etablissement == null;

  /// Parse les champs `payroll_*` d'une réponse API : ils sont à plat sur le
  /// compte utilisateur, l'ancien sous-objet `paie` n'existe plus. Accepte
  /// aussi le sous-objet sérialisé par [toJson] (mêmes clés sous `paie`).
  /// Renvoie `null` quand aucun champ n'est renseigné.
  static EmployeePaie? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final p = EmployeePaie(
      matricule: raw['payroll_number'] as String?,
      typeContrat: raw['payroll_contract_type'] as String?,
      quotaMinutes: (raw['payroll_quota_minutes'] as num?)?.toInt(),
      quotaPeriode: raw['payroll_quota_period'] as String?,
      etablissement: raw['payroll_establishment'] as String?,
    );
    return p.isEmpty ? null : p;
  }

  /// Sérialisation (forme API, à plat) en omettant les champs vides.
  Map<String, dynamic> toJson() => {
        if (matricule != null) 'payroll_number': matricule,
        if (typeContrat != null) 'payroll_contract_type': typeContrat,
        if (quotaMinutes != null) 'payroll_quota_minutes': quotaMinutes,
        if (quotaPeriode != null) 'payroll_quota_period': quotaPeriode,
        if (etablissement != null) 'payroll_establishment': etablissement,
      };
}

class Employee {
  final String id;
  final String nom;
  final String prenom;
  final String phone;
  final String email;
  final String role;
  final EmployeeStatus status;

  /// `null` : le compte utilisateur Laravel ne porte plus d'agrégat d'heures
  /// mensuelles — l'UI masque l'information plutôt qu'elle n'affiche un faux
  /// zéro.
  final int? heuresMois;

  /// `''` quand l'API ne le fournit pas (même remarque que [heuresMois]).
  final String dernierPointage;
  final EmployeePaie? paie;
  final String beneficiaireToday;
  final String addresseToday;
  final double addresseLat;
  final double addresseLng;

  const Employee({
    required this.id,
    required this.nom,
    required this.prenom,
    required this.phone,
    this.email = '',
    this.role = 'employee',
    required this.status,
    this.heuresMois,
    this.dernierPointage = '',
    this.paie,
    this.beneficiaireToday = 'Madame Zamzam',
    this.addresseToday = 'Quartier Tsoundzou Mamoudzou 97600',
    this.addresseLat = -12.7920,
    this.addresseLng = 45.2360,
  });

  String get fullName => '$prenom $nom';

  Employee copyWith({
    String? nom,
    String? prenom,
    String? phone,
    String? email,
    String? role,
    EmployeeStatus? status,
    int? heuresMois,
    String? dernierPointage,
    EmployeePaie? paie,
  }) {
    return Employee(
      id: id,
      nom: nom ?? this.nom,
      prenom: prenom ?? this.prenom,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      role: role ?? this.role,
      status: status ?? this.status,
      heuresMois: heuresMois ?? this.heuresMois,
      dernierPointage: dernierPointage ?? this.dernierPointage,
      paie: paie ?? this.paie,
      beneficiaireToday: beneficiaireToday,
      addresseToday: addresseToday,
      addresseLat: addresseLat,
      addresseLng: addresseLng,
    );
  }
}

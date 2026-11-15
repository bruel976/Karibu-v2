class PointageLocation {
  final String time;
  final double lat;
  final double lng;
  final String? adresse;
  final double? gpsPrecision;
  final String? signature;
  final String? photo;
  final String? beneficiaireSignature;
  final String? nomBeneficiaire;

  const PointageLocation({
    required this.time,
    required this.lat,
    required this.lng,
    this.adresse,
    this.gpsPrecision,
    this.signature,
    this.photo,
    this.beneficiaireSignature,
    this.nomBeneficiaire,
  });
}

/// Statut de résolution d'une anomalie, traduit depuis la base
/// (`open`/`resolved`/`dismissed`) vers le vocabulaire UI.
enum PointageAnomalyStatus { ouverte, resolue, justifiee }

class PointageAnomaly {
  final String? id;
  final String type;
  final String message;
  final PointageAnomalyStatus status;
  final String? detectedAt;
  final String? resolvedAt;
  final String? resolvedBy;
  final String? resolutionNote;

  const PointageAnomaly({
    this.id,
    required this.type,
    required this.message,
    this.status = PointageAnomalyStatus.ouverte,
    this.detectedAt,
    this.resolvedAt,
    this.resolvedBy,
    this.resolutionNote,
  });

  /// Anomalie au format de la relation `anomalies` de la fiche pointage
  /// (`GET /pointages/{id}`) et de la liste `GET /pointages` : clés
  /// snake_case, horodatage en `detected_at`. Une ligne sans `status`
  /// (données déjà synchronisées) bascule sur `ouverte`.
  factory PointageAnomaly.fromJson(Map<String, dynamic> j) => PointageAnomaly(
        id: j['id'] as String?,
        type: (j['type'] as String?) ?? '',
        message: (j['message'] as String?) ?? '',
        status: _anomalyStatusFromApi(j['status'] as String?),
        detectedAt: j['detected_at'] as String?,
        resolvedAt: j['resolved_at'] as String?,
        resolvedBy: j['resolved_by'] as String?,
        resolutionNote: j['resolution_note'] as String?,
      );
}

class PointageSignatures {
  final String employeBase64;
  final String beneficiaireBase64;
  final String nomBeneficiaire;

  const PointageSignatures({
    required this.employeBase64,
    required this.beneficiaireBase64,
    required this.nomBeneficiaire,
  });
}

enum PointageStatus { nonCommence, enCours, termine, anomalie }

class Pointage {
  final String id;
  final String employeeId;
  final String employeeName;
  final String? beneficiaryId;
  final String date;
  final String localisation;
  final PointageLocation? arrivee;
  final PointageLocation? depart;
  final PointageSignatures? arriveeSignatures;
  final PointageSignatures? departSignatures;
  final List<PointageAnomaly> anomalies;
  final PointageStatus status;

  const Pointage({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    this.beneficiaryId,
    required this.date,
    required this.localisation,
    this.arrivee,
    this.depart,
    this.arriveeSignatures,
    this.departSignatures,
    this.anomalies = const [],
    required this.status,
  });

  /// Construit un pointage depuis une ligne JSON de l'API (`GET /pointages`,
  /// `GET /pointages/mine`, `POST /pointages/arrival`, `GET /pointages/{id}`…).
  ///
  /// Les clés sont celles de la base — snake_case anglais (`employee_id`,
  /// `arrival_time`, `arrival_address`…). Deux formes cohabitent :
  /// - les **listes** ne portent que les colonnes légères : pas de signatures,
  ///   photos ni précision GPS — mais la relation `anomalies` y figure désormais
  ///   avec ses champs de résolution (`status`, `resolution_note`…) ;
  /// - la **fiche détail** (`GET /pointages/{id}`) est complète.
  ///
  /// Les champs absents deviennent simplement `null`. Le statut métier
  /// (`not_started`/`in_progress`/`completed`/`anomaly`) est traduit ici vers
  /// le vocabulaire UI — les écrans ne voient jamais les valeurs de la base.
  factory Pointage.fromJson(Map<String, dynamic> j) {
    final rawAnomalies = j['anomalies'] as List<dynamic>? ?? const [];
    return Pointage(
      id: (j['id'] as String?) ?? '',
      employeeId: (j['employee_id'] as String?) ?? '',
      employeeName: (j['employee_name'] as String?) ?? '',
      beneficiaryId: j['beneficiary_id'] as String?,
      date: _apiDay(j['date']),
      localisation: (j['location'] as String?) ?? '',
      arrivee: _sideFromJson(j, 'arrival'),
      depart: _sideFromJson(j, 'departure'),
      anomalies: rawAnomalies
          .map((a) => PointageAnomaly.fromJson(a as Map<String, dynamic>))
          .toList(),
      status: _statusFromApi(j['status'] as String?),
    );
  }

  int get dureeMinutes {
    if (arrivee == null || depart == null) return 0;
    final a = _parseHm(arrivee!.time);
    final d = _parseHm(depart!.time);
    if (a == null || d == null) return 0;
    var diff = d - a;
    if (diff < 0) diff += 24 * 60;
    return diff;
  }

  String get duree {
    if (arrivee == null) return '-';
    if (depart == null) {
      return (status == PointageStatus.enCours || status == PointageStatus.anomalie) ? 'En cours' : '-';
    }
    final mins = dureeMinutes;
    if (mins == 0) return '-';
    final h = mins ~/ 60;
    final m = mins % 60;
    return '${h}h${m.toString().padLeft(2, '0')}';
  }

  Pointage copyWith({
    String? localisation,
    PointageLocation? arrivee,
    PointageLocation? depart,
    PointageSignatures? arriveeSignatures,
    PointageSignatures? departSignatures,
    List<PointageAnomaly>? anomalies,
    PointageStatus? status,
  }) {
    return Pointage(
      id: id,
      employeeId: employeeId,
      employeeName: employeeName,
      beneficiaryId: beneficiaryId,
      date: date,
      localisation: localisation ?? this.localisation,
      arrivee: arrivee ?? this.arrivee,
      depart: depart ?? this.depart,
      arriveeSignatures: arriveeSignatures ?? this.arriveeSignatures,
      departSignatures: departSignatures ?? this.departSignatures,
      anomalies: anomalies ?? this.anomalies,
      status: status ?? this.status,
    );
  }
}

int? _parseHm(String t) {
  final parts = t.split(':');
  if (parts.length < 2) return null;
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null) return null;
  return h * 60 + m;
}

/// Jour civil 'YYYY-MM-DD' depuis la colonne `date` de l'API. Le cast Eloquent
/// `date` sérialise en ISO 8601 (`2026-09-29T00:00:00.000000Z`, l'application
/// tournant en UTC) : on n'en garde que la partie date, directement comparable
/// aux jours civils de `civil_time.dart`.
String _apiDay(Object? raw) {
  if (raw is! String) return '';
  return raw.length >= 10 ? raw.substring(0, 10) : raw;
}

/// Côté arrivée (`prefix == 'arrival'`) ou départ (`'departure'`) d'une ligne
/// JSON API : les clés sont plates (`arrival_lat`, `departure_address`…).
/// Renvoie `null` tant que le geste n'a pas été pointé — le serveur ne renvoie
/// `arrival_time` / `departure_time` qu'après coup.
PointageLocation? _sideFromJson(Map<String, dynamic> j, String prefix) {
  final time = j['${prefix}_time'] as String?;
  if (time == null) return null;
  return PointageLocation(
    time: time.length >= 5 ? time.substring(0, 5) : time,
    lat: _asDouble(j['${prefix}_lat']) ?? 0,
    lng: _asDouble(j['${prefix}_lng']) ?? 0,
    adresse: j['${prefix}_address'] as String?,
    gpsPrecision: _asDouble(j['${prefix}_gps_accuracy']),
    signature: j['${prefix}_employee_signature'] as String?,
    photo: j['${prefix}_photo'] as String?,
    beneficiaireSignature: j['${prefix}_beneficiary_signature'] as String?,
    nomBeneficiaire: j['${prefix}_beneficiary_name'] as String?,
  );
}

/// Les casts Eloquent `decimal:n` sérialisent en chaîne : accepte donc aussi
/// bien un nombre qu'une chaîne.
double? _asDouble(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

/// Traduit le statut de la base (`PointageSession::STATUSES`) vers le
/// vocabulaire UI français.
PointageStatus _statusFromApi(String? s) => switch (s) {
      'in_progress' => PointageStatus.enCours,
      'completed' => PointageStatus.termine,
      'anomaly' => PointageStatus.anomalie,
      _ => PointageStatus.nonCommence,
    };

/// Traduit le statut de la relation `anomalies` (`open`/`resolved`/`dismissed`)
/// vers le vocabulaire UI français.
PointageAnomalyStatus _anomalyStatusFromApi(String? s) => switch (s) {
      'resolved' => PointageAnomalyStatus.resolue,
      'dismissed' => PointageAnomalyStatus.justifiee,
      _ => PointageAnomalyStatus.ouverte,
    };


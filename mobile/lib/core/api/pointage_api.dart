import '../models/pointage.dart';
import 'api_client.dart';

/// Client HTTP des pointages.
///
/// Convention de temps — l'heure du serveur fait foi :
/// - Les gestes de terrain (`recordArrivee`, `recordDepart`) n'envoient aucun
///   timestamp : le serveur horodate l'arrivée et le départ à la réception, en
///   heure civile de Mayotte (`date`, `arrival_time`, `departure_time`).
/// - Exception pour l'arrivée : `arrival_captured_time` / `arrival_captured_date`
///   portent l'heure civile de Mayotte affichée au téléphone au moment de la
///   validation. Ce n'est pas une heure certifiée : le serveur s'en sert
///   uniquement pour la règle de retard, et l'ignore si elle n'appartient pas
///   au jour civil de la réception. L'horodatage officiel reste celui du serveur.
/// - Les valeurs reçues sont des valeurs **civiles de Mayotte** : les afficher
///   telles quelles, jamais les reconvertir dans le fuseau de l'appareil.
///   `core/utils/civil_time.dart` ne sert désormais qu'à l'affichage local
///   (horloge, calendrier) et au libellé des placeholders de la file hors
///   ligne — plus à l'envoi.
/// - Corps et réponses sont en snake_case anglais ; la traduction vers le
///   vocabulaire UI (`Pointage`, `PointageStatus`) vit dans `Pointage.fromJson`.
class PointageApi {
  PointageApi(this._client);
  final ApiClient _client;

  /// Pointe une arrivée pour l'employé connecté. Le corps est plat, en clés
  /// `arrival_*` (l'ancien corps imbriqué `localisation` n'existe plus) ;
  /// l'heure est fixée par le serveur. [arrivalCapturedTime]
  /// ('HH:mm' ou 'HH:mm:ss') et [arrivalCapturedDate] ('YYYY-MM-DD') sont
  /// l'heure et la date civiles de Mayotte affichées au téléphone au moment de
  /// la validation : indicatives, utilisées par le serveur pour la règle de
  /// retard uniquement. Réponse 201 : le pointage créé.
  Future<Pointage> recordArrivee({
    required double lat,
    required double lng,
    double? precision,
    String? adresse,
    String? signatureBase64,
    String? photoBase64,
    String? beneficiaryId,
    String? arrivalCapturedTime,
    String? arrivalCapturedDate,
  }) async {
    final res = await _client.post('/pointages/arrival', {
      'arrival_lat': lat,
      'arrival_lng': lng,
      if (precision != null) 'arrival_gps_accuracy': precision,
      if (adresse != null) 'arrival_address': adresse,
      if (signatureBase64 != null)
        'arrival_employee_signature': signatureBase64,
      if (photoBase64 != null) 'arrival_photo': photoBase64,
      if (beneficiaryId != null) 'beneficiary_id': beneficiaryId,
      if (arrivalCapturedTime != null)
        'arrival_captured_time': arrivalCapturedTime,
      if (arrivalCapturedDate != null)
        'arrival_captured_date': arrivalCapturedDate,
      'arrival_device_id': _client.deviceId,
    });
    return Pointage.fromJson(res['data'] as Map<String, dynamic>);
  }

  /// Pointe un départ. Sans [pointageId], le serveur retrouve la mission
  /// ouverte de l'employé (409 `NO_OPEN_POINTAGE` s'il n'y en a pas) ; un
  /// départ déjà pointé renvoie 409 `POINTAGE_ALREADY_CLOSED`.
  Future<Pointage> recordDepart({
    String? pointageId,
    required double lat,
    required double lng,
    double? precision,
    String? adresse,
    String? signatureBase64,
    String? beneficiaryId,
  }) async {
    final res = await _client.post('/pointages/departure', {
      if (pointageId != null) 'pointage_id': pointageId,
      'departure_lat': lat,
      'departure_lng': lng,
      if (precision != null) 'departure_gps_accuracy': precision,
      if (adresse != null) 'departure_address': adresse,
      if (signatureBase64 != null)
        'departure_employee_signature': signatureBase64,
      if (beneficiaryId != null) 'beneficiary_id': beneficiaryId,
      'departure_device_id': _client.deviceId,
    });
    return Pointage.fromJson(res['data'] as Map<String, dynamic>);
  }

  /// Mes pointages du mois [mois] ('YYYY-MM' ; sans valeur, le serveur retombe
  /// sur le mois civil courant à Mayotte). L'endpoint est toujours celui de
  /// l'acteur authentifié — il n'accepte pas de cibler un autre employé. La
  /// réponse est paginée : toutes les pages sont lues. Les lignes ne portent
  /// que les colonnes légères (ni signatures, ni photos, ni précision GPS —
  /// voir [getPointage]) ; la relation `anomalies` y figure avec ses champs
  /// de résolution.
  Future<List<Pointage>> getMyMonth({String? mois}) async {
    final items = <Pointage>[];
    var page = 1;
    while (true) {
      final res = await _client.get('/pointages/mine', query: {
        if (mois != null) 'mois': mois,
        'per_page': '200',
        'page': '$page',
      });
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

  /// Fiche détail d'un pointage (`GET /pointages/{id}`) : modèle complet —
  /// signatures, photos, précision GPS — et relation `anomalies` (que les
  /// listes portent aussi, sans les médias). Seule source des signatures,
  /// photos et précision GPS.
  Future<Pointage> getPointage(String id) async {
    final res = await _client.get('/pointages/$id');
    return Pointage.fromJson(res['data'] as Map<String, dynamic>);
  }

  /// Résout ou justifie une anomalie d'un pointage
  /// (`POST /pointages/{pointageId}/anomalies/{anomalyId}/resolve`).
  /// [action] vaut `'resolved'` (corrigée, note optionnelle) ou `'dismissed'`
  /// (justifiée, [note] alors obligatoire — max 2000 caractères). Réponse 200 :
  /// l'anomalie avec son nouveau `status`.
  Future<PointageAnomaly> resolveAnomaly({
    required String pointageId,
    required String anomalyId,
    required String action,
    String? note,
  }) async {
    final res = await _client.post(
      '/pointages/$pointageId/anomalies/$anomalyId/resolve',
      {
        'action': action,
        if (note != null) 'note': note,
      },
    );
    return PointageAnomaly.fromJson(res['data'] as Map<String, dynamic>);
  }
}

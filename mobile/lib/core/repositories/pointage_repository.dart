import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../api/api_client.dart';
import '../api/api_providers.dart';
import '../models/pointage.dart';
import '../services/connectivity_service.dart';
import '../services/local_database.dart';
import '../utils/civil_time.dart';

/// Sync status for locally stored entities.
enum SyncStatus { synced, pending, failed }

/// Préfixes des identifiants **synthétiques**, fabriqués par le client et
/// inconnus du serveur :
/// - `local-<millis>` : placeholder d'un pointage enregistré hors ligne, encore
///   en file d'attente ;
/// - `partial-<date>-<n>` : hérité d'un ancien résumé mensuel qui ne garantissait
///   pas d'identifiants ; les réponses actuelles portent toujours `id`, il ne
///   subsiste que dans les bases locales anciennes.
///
/// Les envoyer dans `pointage_id` ferait échouer la règle `uuid` côté serveur
/// (422) : il faut les écarter et laisser le serveur résoudre la mission
/// ouverte de l'employé.
const List<String> syntheticPointageIdPrefixes = ['local-', 'partial-'];

/// Vrai si [id] est un identifiant fabriqué par le client (cf.
/// [syntheticPointageIdPrefixes]) et donc inutilisable dans un appel API.
bool isSyntheticPointageId(String id) =>
    syntheticPointageIdPrefixes.any(id.startsWith);

/// Nombre de tentatives de synchronisation avant archivage d'une opération.
const int maxSyncAttempts = 3;

/// `entity_type` sous lequel une opération définitivement refusée par le
/// serveur est archivée. Elle quitte ainsi la file active — sans être détruite.
const String failedPointageEntityType = 'pointage_failed';

/// Codes HTTP qui signalent un problème de transport ou de charge, et non une
/// requête invalide : l'opération doit être réessayée telle quelle, sans
/// consommer de tentative. Un 5xx applicatif (500) et les 4xx métier n'en font
/// pas partie — les rejouer indéfiniment ne servirait à rien.
const Set<int> retryableHttpStatuses = {408, 425, 429, 502, 503, 504};

/// Vrai si l'échec est imputable au réseau ou à une indisponibilité passagère,
/// et non à une requête que le serveur refusera toujours.
///
/// Sert à deux décisions : basculer un pointage en file locale plutôt que
/// d'échouer devant l'utilisateur, et suspendre la synchronisation en
/// préservant l'ordre de la file.
bool isRetryableError(Object error) {
  if (error is ApiError) return retryableHttpStatuses.contains(error.status);
  if (error is TimeoutException) return true;
  final msg = error.toString().toLowerCase();
  return msg.contains('socketexception') ||
      msg.contains('clientexception') ||
      msg.contains('handshakeexception') ||
      msg.contains('httpexception') ||
      msg.contains('failed host lookup') ||
      msg.contains('connection refused') ||
      msg.contains('connection reset') ||
      msg.contains('connection closed') ||
      msg.contains('network is unreachable') ||
      msg.contains('timeout');
}

/// Sort réservé à une opération de file dont l'envoi vient d'échouer.
enum SyncFailureAction {
  /// Erreur réseau : arrêter la passe, réessayer plus tard, ordre préservé.
  stopAndRetryLater,

  /// Erreur applicative : compter la tentative et **continuer** avec la suite.
  countAttemptAndContinue,

  /// Trop de tentatives : sortir l'opération de la file active (archivage).
  archive,
}

/// Décide du sort d'une opération après un échec d'envoi.
/// [previousAttempts] est le nombre d'échecs déjà enregistrés pour elle.
SyncFailureAction classifySyncFailure(Object error, int previousAttempts) {
  if (isRetryableError(error)) return SyncFailureAction.stopAndRetryLater;
  return previousAttempts + 1 >= maxSyncAttempts
      ? SyncFailureAction.archive
      : SyncFailureAction.countAttemptAndContinue;
}

/// Réécrit le `pointageId` d'un départ en file : un placeholder `local-…` est
/// remplacé par l'identifiant réel dès que l'arrivée correspondante a été
/// acceptée, sinon il est effacé pour laisser le serveur résoudre par la date.
String? resolvePendingDepartId(String? queuedId, Map<String, String> resolvedIds) {
  if (queuedId == null) return null;
  final resolved = resolvedIds[queuedId];
  if (resolved != null) return resolved;
  return isSyntheticPointageId(queuedId) ? null : queuedId;
}

/// Bilan d'une passe de vidage de file.
class QueueDrainReport {
  const QueueDrainReport({
    required this.succeeded,
    required this.retried,
    required this.archived,
    required this.stopped,
  });

  /// Opérations transmises au serveur avec succès.
  final int succeeded;

  /// Opérations refusées, laissées en file pour une nouvelle tentative.
  final int retried;

  /// Opérations sorties de la file après [maxSyncAttempts] refus.
  final int archived;

  /// Vrai si la passe s'est arrêtée avant la fin (erreur réseau).
  final bool stopped;
}

/// Vide une file d'opérations dans l'ordre.
///
/// Toutes les entrées/sorties passent par des callbacks : la fonction ne connaît
/// ni SQLite ni HTTP, ce qui la rend testable sans dépendance (cf.
/// `test/core/repositories/sync_queue_test.dart`).
///
/// Invariant garanti : **une opération refusée par le serveur ne bloque jamais
/// les suivantes**. Seule une erreur réseau interrompt la passe, afin de
/// préserver l'ordre chronologique.
Future<QueueDrainReport> drainQueue<T, R>({
  required List<T> operations,
  required int Function(T op) attemptsOf,
  required Future<R> Function(T op) send,
  required Future<void> Function(T op, R result) onSuccess,
  required Future<void> Function(T op, int attempts) onCountAttempt,
  required Future<void> Function(T op, int attempts, Object error) onArchive,
}) async {
  var succeeded = 0;
  var retried = 0;
  var archived = 0;

  for (final op in operations) {
    try {
      final result = await send(op);
      await onSuccess(op, result);
      succeeded++;
    } catch (error) {
      final previous = attemptsOf(op);
      switch (classifySyncFailure(error, previous)) {
        case SyncFailureAction.stopAndRetryLater:
          return QueueDrainReport(
            succeeded: succeeded,
            retried: retried,
            archived: archived,
            stopped: true,
          );
        case SyncFailureAction.countAttemptAndContinue:
          await onCountAttempt(op, previous + 1);
          retried++;
        case SyncFailureAction.archive:
          await onArchive(op, previous + 1, error);
          archived++;
      }
    }
  }

  return QueueDrainReport(
    succeeded: succeeded,
    retried: retried,
    archived: archived,
    stopped: false,
  );
}

/// Offline-first repository for pointages.
/// Reads from local SQLite, syncs with API when online.
class PointageRepository {
  PointageRepository(this._ref);
  final Ref _ref;

  LocalDatabase get _db => LocalDatabase.instance;

  bool get _hasLocal => _db.isAvailable;

  /// Empêche deux passes de synchronisation concurrentes (déclenchement par le
  /// `SyncEngine` et vidage immédiat après un enregistrement, par exemple) de
  /// rejouer la même opération.
  bool _syncing = false;

  /// Get all pointages for a given month from local cache.
  Future<List<Pointage>> getMonthPointages({String? mois}) async {
    if (!_hasLocal) return [];
    final month = mois ?? civilMonth();
    final rows = await _db.db.query(
      'pointages',
      where: "date LIKE ?",
      whereArgs: ['$month%'],
      orderBy: 'date DESC',
    );
    return rows.map(_rowToPointage).toList();
  }

  /// Refresh pointages from API and save to local cache.
  /// Returns the updated list. Silently fails if offline.
  ///
  /// Le serveur n'accepte plus de cibler un autre employé : `/pointages/mine`
  /// renvoie toujours les pointages de l'acteur authentifié, complets
  /// (identifiants, coordonnées) contrairement à l'ancien résumé.
  Future<List<Pointage>> refreshFromApi({String? mois}) async {
    if (!ConnectivityService.instance.isOnline) {
      return getMonthPointages(mois: mois);
    }
    try {
      final api = await _ref.read(pointageApiProvider.future);
      final pointages = await api.getMyMonth(mois: mois);
      // Clear stale entries for this month before saving fresh data.
      // Uniquement les lignes déjà synchronisées : un placeholder encore en file
      // d'attente n'existe pas dans la réponse serveur, l'effacer ferait
      // disparaître de l'écran un pointage non encore transmis.
      if (_hasLocal) {
        final month = mois ?? civilMonth();
        await _db.db.delete(
          'pointages',
          where: "date LIKE ? AND sync_status = ?",
          whereArgs: ['$month%', SyncStatus.synced.name],
        );
        await _savePointagesToLocal(pointages);
      }
      // Compléter avec les pointages locaux non transmis, absents de la réponse.
      final unsynced = await _unsyncedPointages(mois ?? civilMonth());
      if (unsynced.isEmpty) return pointages;
      final known = pointages.map((p) => p.id).toSet();
      return [...pointages, ...unsynced.where((p) => !known.contains(p.id))]
        ..sort((a, b) => b.date.compareTo(a.date));
    } catch (_) {
      return getMonthPointages(mois: mois);
    }
  }

  /// Pointages du mois encore en attente ou en échec de synchronisation.
  Future<List<Pointage>> _unsyncedPointages(String month) async {
    if (!_hasLocal) return const [];
    final rows = await _db.db.query(
      'pointages',
      where: "date LIKE ? AND sync_status <> ?",
      whereArgs: ['$month%', SyncStatus.synced.name],
      orderBy: 'date DESC',
    );
    return rows.map(_rowToPointage).toList();
  }

  /// Enregistre une arrivée. En ligne, le serveur horodate à la réception :
  /// [timestamp] n'est **plus envoyé** — il ne sert qu'à libeller le
  /// placeholder local quand le pointage part en file hors ligne (jour et
  /// heure civils de Mayotte, cf. `civil_time.dart`), pour que l'employé y
  /// lise l'heure qu'il a saisie.
  ///
  /// [arrivalCapturedTime] ('HH:mm') et [arrivalCapturedDate] ('YYYY-MM-DD')
  /// sont l'heure et la date civiles de Mayotte affichées au téléphone au
  /// moment de la validation. Figées ici, elles sont envoyées telles quelles
  /// à la requête en ligne comme au rejeu hors ligne : c'est ce qui permet au
  /// serveur d'appliquer la règle de retard sur l'heure vue par l'employé,
  /// même si la file n'est vidée que des heures plus tard. Valeurs
  /// indicatives — l'horodatage officiel reste celui du serveur.
  Future<Pointage> recordArrivee({
    required double lat,
    required double lng,
    String? adresse,
    String? signatureBase64,
    String? photoBase64,
    String? beneficiaryId,
    String? arrivalCapturedTime,
    String? arrivalCapturedDate,
    required String employeeId,
    DateTime? timestamp,
  }) async {
    // Le `timestamp` du payload est une donnée locale : il pilote le
    // placeholder de la file hors ligne (`_effectiveInstant`), mais ne part
    // plus vers le serveur, l'heure de réception faisant foi. Les
    // `arrivalCaptured*` sont au contraire transmis au serveur, telles
    // quelles et figées au moment du pointage.
    final payload = {
      'type': 'arrivee',
      'lat': lat,
      'lng': lng,
      if (adresse != null) 'adresse': adresse,
      if (signatureBase64 != null) 'signature': signatureBase64,
      if (photoBase64 != null) 'photo': photoBase64,
      if (beneficiaryId != null) 'beneficiaryId': beneficiaryId,
      if (arrivalCapturedTime != null)
        'arrivalCapturedTime': arrivalCapturedTime,
      if (arrivalCapturedDate != null)
        'arrivalCapturedDate': arrivalCapturedDate,
      if (timestamp != null) 'timestamp': timestamp.toUtc().toIso8601String(),
    };

    if (ConnectivityService.instance.isOnline) {
      try {
        final api = await _ref.read(pointageApiProvider.future);
        final p = await api.recordArrivee(
          lat: lat,
          lng: lng,
          adresse: adresse,
          signatureBase64: signatureBase64,
          photoBase64: photoBase64,
          beneficiaryId: beneficiaryId,
          arrivalCapturedTime: arrivalCapturedTime,
          arrivalCapturedDate: arrivalCapturedDate,
        );
        if (_hasLocal) await _savePointageToLocal(p, SyncStatus.synced);
        return p;
      } catch (e) {
        if (isRetryableError(e) && _hasLocal) {
          return _saveOfflineArrivee(payload, employeeId);
        }
        rethrow;
      }
    }

    if (!_hasLocal) {
      throw StateError('Offline recording unavailable on this platform');
    }
    return _saveOfflineArrivee(payload, employeeId);
  }

  /// Enregistre un départ. Comme pour l'arrivée, le serveur horodate à la
  /// réception : [timestamp] n'est plus envoyé et ne sert qu'au placeholder
  /// de la file hors ligne (cf. [recordArrivee]).
  Future<Pointage> recordDepart({
    String? pointageId,
    required double lat,
    required double lng,
    String? adresse,
    String? signatureBase64,
    String? beneficiaryId,
    required String employeeId,
    DateTime? timestamp,
  }) async {
    // Un identifiant synthétique ne veut rien dire pour le serveur : on le
    // remplace par `null` afin que celui-ci résolve la mission ouverte du jour.
    final serverId = (pointageId != null && !isSyntheticPointageId(pointageId))
        ? pointageId
        : null;

    // Si l'arrivée correspondante est encore dans la file locale, elle n'existe
    // pas côté serveur : envoyer le départ maintenant renverrait un
    // `409 NO_OPEN_POINTAGE` (le serveur ne trouverait aucune mission ouverte).
    // Le départ doit donc partir *derrière* l'arrivée, même si l'appareil est
    // en ligne. `syncPending` réécrira le `pointage_id` avec l'identifiant réel
    // dès que l'arrivée sera acceptée.
    final blockingLocalId = serverId == null && _hasLocal
        ? await _pendingArriveeLocalId(civilDay(timestamp))
        : null;

    final payload = {
      'type': 'depart',
      if (serverId != null) 'pointageId': serverId
      else if (blockingLocalId != null) 'pointageId': blockingLocalId,
      'lat': lat,
      'lng': lng,
      if (adresse != null) 'adresse': adresse,
      if (signatureBase64 != null) 'signature': signatureBase64,
      if (beneficiaryId != null) 'beneficiaryId': beneficiaryId,
      if (timestamp != null) 'timestamp': timestamp.toUtc().toIso8601String(),
    };

    if (blockingLocalId != null) {
      final local =
          await _saveOfflineDepart(payload, employeeId, blockingLocalId);
      // En ligne, on tente immédiatement de vider la file (arrivée puis départ)
      // sans faire attendre l'utilisateur.
      if (ConnectivityService.instance.isOnline) {
        unawaited(syncPending());
      }
      return local;
    }

    if (ConnectivityService.instance.isOnline) {
      try {
        final api = await _ref.read(pointageApiProvider.future);
        final p = await api.recordDepart(
          pointageId: serverId,
          lat: lat,
          lng: lng,
          adresse: adresse,
          signatureBase64: signatureBase64,
          beneficiaryId: beneficiaryId,
        );
        if (_hasLocal) await _savePointageToLocal(p, SyncStatus.synced);
        return p;
      } catch (e) {
        if (isRetryableError(e) && _hasLocal) {
          return _saveOfflineDepart(payload, employeeId, serverId);
        }
        rethrow;
      }
    }

    if (!_hasLocal) {
      throw StateError('Offline recording unavailable on this platform');
    }
    return _saveOfflineDepart(payload, employeeId, serverId);
  }

  /// Résout (`action: 'resolved'`) ou justifie (`action: 'dismissed'`, [note]
  /// alors obligatoire) une anomalie d'un pointage. Action d'administration en
  /// ligne : une erreur réseau ou applicative remonte à l'appelant, sans repli
  /// hors ligne. Après un appel réussi, le statut est persisté dans la copie
  /// locale du pointage (les anomalies voyagent dans `json_data`).
  Future<PointageAnomaly> resolveAnomaly({
    required String pointageId,
    required String anomalyId,
    required String action,
    String? note,
  }) async {
    final api = await _ref.read(pointageApiProvider.future);
    final updated = await api.resolveAnomaly(
      pointageId: pointageId,
      anomalyId: anomalyId,
      action: action,
      note: note,
    );
    if (_hasLocal) await _persistAnomalyResolution(pointageId, updated);
    return updated;
  }

  /// `localId` de l'arrivée encore en file d'attente pour le jour civil [day],
  /// s'il y en a une. C'est cette arrivée que le serveur ne connaît pas encore.
  Future<String?> _pendingArriveeLocalId(String day) async {
    final rows = await _db.db.query(
      'pending_operations',
      where: "entity_type = 'pointage' AND operation = 'arrivee'",
      orderBy: 'created_at ASC, id ASC',
    );
    for (final row in rows) {
      final payload = _decodePayload(row['payload']);
      final localId = payload?['localId'] as String?;
      if (localId == null) continue;
      final tsRaw = payload?['timestamp'] as String?;
      final instant = tsRaw != null ? DateTime.tryParse(tsRaw) : null;
      // Sans horodatage explicite, l'arrivée a été enregistrée « maintenant » :
      // on se rabat sur la date du placeholder local.
      final arriveeDay = instant != null
          ? civilDay(instant)
          : await _pointageDay(localId);
      if (arriveeDay == null || arriveeDay == day) return localId;
    }
    return null;
  }

  Future<String?> _pointageDay(String id) async {
    final rows = await _db.db.query(
      'pointages',
      columns: ['date'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['date'] as String?;
  }

  /// Get pending operations count.
  Future<int> getPendingCount() async {
    if (!_hasLocal) return 0;
    final result = await _db.db.rawQuery(
      "SELECT COUNT(*) as cnt FROM pending_operations WHERE entity_type = 'pointage'",
    );
    return (result.first['cnt'] as int?) ?? 0;
  }

  /// Nombre d'opérations définitivement refusées par le serveur et archivées.
  /// Elles ne bloquent plus la file, mais doivent être signalées : le pointage
  /// correspondant n'a jamais atteint le serveur et n'entrera pas en paie.
  Future<int> getFailedCount() async {
    if (!_hasLocal) return 0;
    final result = await _db.db.rawQuery(
      'SELECT COUNT(*) as cnt FROM pending_operations WHERE entity_type = ?',
      [failedPointageEntityType],
    );
    return (result.first['cnt'] as int?) ?? 0;
  }

  /// Flush all pending pointage operations to the API.
  ///
  /// Ordre et blocage — le point critique de cette méthode :
  /// - une erreur **réseau** interrompt la passe : l'ordre chronologique doit
  ///   être préservé (une arrivée avant son départ), et la connexion réessaiera
  ///   au prochain changement de connectivité ;
  /// - une erreur **applicative** (le serveur a répondu et refuse l'opération)
  ///   n'interrompt plus rien : elle est comptée puis la file continue. C'était
  ///   la cause du blocage définitif de la file — une seule opération invalide
  ///   gelait tous les pointages suivants.
  Future<void> syncPending() async {
    if (!_hasLocal || !ConnectivityService.instance.isOnline) return;
    if (_syncing) return;
    _syncing = true;
    try {
      await _drainPendingQueue();
    } finally {
      _syncing = false;
    }
  }

  Future<void> _drainPendingQueue() async {
    final rows = await _db.db.query(
      'pending_operations',
      where: "entity_type = 'pointage'",
      orderBy: 'created_at ASC, id ASC',
    );

    // `local-<millis>` → identifiant réel, alimenté à mesure que les arrivées
    // sont acceptées, afin de réécrire le `pointageId` des départs qui suivent.
    final resolvedIds = <String, String>{};

    await drainQueue<Map<String, Object?>, Pointage?>(
      operations: rows,
      attemptsOf: (row) => (row['retry_count'] as int?) ?? 0,
      send: (row) async {
        final payload = _decodePayload(row['payload']);
        if (payload == null) {
          throw const FormatException('Opération illisible en file locale');
        }
        return _sendPendingOperation(payload, resolvedIds);
      },
      onSuccess: (row, result) async {
        final payload = _decodePayload(row['payload']);
        await _db.db
            .delete('pending_operations', where: 'id = ?', whereArgs: [row['id']]);
        if (result == null) return;
        final localId = payload?['localId'] as String?;
        if (localId != null) {
          resolvedIds[localId] = result.id;
          if (localId != result.id) {
            await _db.db
                .delete('pointages', where: 'id = ?', whereArgs: [localId]);
          }
        }
        await _savePointageToLocal(result, SyncStatus.synced);
      },
      onCountAttempt: (row, attempts) async {
        await _db.db.update(
          'pending_operations',
          {'retry_count': attempts},
          where: 'id = ?',
          whereArgs: [row['id']],
        );
      },
      onArchive: (row, attempts, error) => _archiveOperation(row, attempts, error),
    );
  }

  Future<Pointage?> _sendPendingOperation(
    Map<String, dynamic> payload,
    Map<String, String> resolvedIds,
  ) async {
    final api = await _ref.read(pointageApiProvider.future);
    final type = payload['type'] as String?;

    // Le `timestamp` éventuellement présent dans la payload est une relique
    // locale (libellé du placeholder) : il n'est jamais renvoyé au serveur,
    // qui horodate à la réception. Les `arrivalCaptured*`, eux, sont rejoués
    // tels quels : figés au moment du pointage, ils portent l'heure que
    // l'employé avait sous les yeux, même si la synchro a lieu plus tard.
    if (type == 'arrivee') {
      return api.recordArrivee(
        lat: (payload['lat'] as num).toDouble(),
        lng: (payload['lng'] as num).toDouble(),
        adresse: payload['adresse'] as String?,
        signatureBase64: payload['signature'] as String?,
        photoBase64: payload['photo'] as String?,
        beneficiaryId: payload['beneficiaryId'] as String?,
        arrivalCapturedTime: payload['arrivalCapturedTime'] as String?,
        arrivalCapturedDate: payload['arrivalCapturedDate'] as String?,
      );
    }
    if (type == 'depart') {
      return api.recordDepart(
        pointageId: resolvePendingDepartId(
          payload['pointageId'] as String?,
          resolvedIds,
        ),
        lat: (payload['lat'] as num).toDouble(),
        lng: (payload['lng'] as num).toDouble(),
        adresse: payload['adresse'] as String?,
        signatureBase64: payload['signature'] as String?,
        beneficiaryId: payload['beneficiaryId'] as String?,
      );
    }
    return null;
  }

  /// Archive une opération définitivement refusée.
  ///
  /// **Décision assumée** : ni conservation éternelle en file (elle bloquerait
  /// ou ferait boucler tous les pointages suivants), ni suppression silencieuse
  /// (un pointage disparaîtrait sans que personne ne le sache). La ligne est
  /// déplacée hors de la file active sous `entity_type = 'pointage_failed'` :
  /// la charge utile reste intacte et consultable, le motif de l'échec est
  /// enregistré, et le pointage local passe en `sync_status = 'failed'` pour
  /// être signalé à l'employé, qui peut ressaisir sa mission.
  Future<void> _archiveOperation(
    Map<String, Object?> row,
    int attempts,
    Object error,
  ) async {
    final payload = _decodePayload(row['payload']) ?? <String, dynamic>{};
    payload['syncError'] = error.toString();
    payload['failedAt'] = DateTime.now().toUtc().toIso8601String();
    await _db.db.update(
      'pending_operations',
      {
        'entity_type': failedPointageEntityType,
        'retry_count': attempts,
        'payload': jsonEncode(payload),
      },
      where: 'id = ?',
      whereArgs: [row['id']],
    );
    final localId = payload['localId'] as String?;
    if (localId != null) {
      await _db.db.update(
        'pointages',
        {'sync_status': SyncStatus.failed.name},
        where: 'id = ?',
        whereArgs: [localId],
      );
    }
  }

  Map<String, dynamic>? _decodePayload(Object? raw) {
    if (raw is! String) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  // --- Private helpers ---

  /// Instant de référence du placeholder local : l'horodatage choisi par
  /// l'employé s'il y en a un, sinon l'instant courant.
  ///
  /// L'heure du serveur faisant foi à la réception, cet instant n'est plus
  /// envoyé : il ne sert qu'à libeller le placeholder (jour et heure civils
  /// de Mayotte), pour que l'employé y lise l'heure qu'il a saisie. Après la
  /// synchronisation, l'heure affichée devient celle du serveur.
  static DateTime _effectiveInstant(Map<String, dynamic> payload) {
    final raw = payload['timestamp'] as String?;
    return (raw != null ? DateTime.tryParse(raw) : null) ?? DateTime.now();
  }

  Future<Pointage> _saveOfflineArrivee(Map<String, dynamic> payload, String employeeId) async {
    final now = DateTime.now();
    final instant = _effectiveInstant(payload);
    final localId = 'local-${now.millisecondsSinceEpoch}';
    final today = civilDay(instant);
    final time = civilTime(instant);

    payload['localId'] = localId;

    // Save pending operation
    await _db.db.insert('pending_operations', {
      'entity_type': 'pointage',
      'operation': 'arrivee',
      'payload': jsonEncode(payload),
      'created_at': now.toIso8601String(),
    });

    // Create local placeholder pointage
    final pointage = Pointage(
      id: localId,
      employeeId: employeeId,
      employeeName: '',
      beneficiaryId: payload['beneficiaryId'] as String?,
      date: today,
      localisation: payload['adresse'] as String? ?? '',
      arrivee: PointageLocation(
        time: time,
        lat: (payload['lat'] as num).toDouble(),
        lng: (payload['lng'] as num).toDouble(),
        adresse: payload['adresse'] as String?,
        photo: payload['photo'] as String?,
      ),
      status: PointageStatus.enCours,
    );

    await _savePointageToLocal(pointage, SyncStatus.pending);
    return pointage;
  }

  Future<Pointage> _saveOfflineDepart(
    Map<String, dynamic> payload,
    String employeeId,
    String? pointageId,
  ) async {
    final now = DateTime.now();
    final instant = _effectiveInstant(payload);
    final today = civilDay(instant);
    final time = civilTime(instant);

    payload['localId'] = pointageId ?? 'local-${now.millisecondsSinceEpoch}';

    // Save pending operation
    await _db.db.insert('pending_operations', {
      'entity_type': 'pointage',
      'operation': 'depart',
      'payload': jsonEncode(payload),
      'created_at': now.toIso8601String(),
    });

    // Update existing local pointage if we have one
    if (pointageId != null) {
      final existing = await _db.db.query('pointages', where: 'id = ?', whereArgs: [pointageId]);
      if (existing.isNotEmpty) {
        final p = _rowToPointage(existing.first);
        final updated = p.copyWith(
          depart: PointageLocation(
            time: time,
            lat: (payload['lat'] as num).toDouble(),
            lng: (payload['lng'] as num).toDouble(),
            adresse: payload['adresse'] as String?,
            photo: payload['photo'] as String?,
          ),
          status: PointageStatus.termine,
        );
        await _savePointageToLocal(updated, SyncStatus.pending);
        return updated;
      }
    }

    // Create a new local pointage for depart
    final localId = payload['localId'] as String;
    final pointage = Pointage(
      id: localId,
      employeeId: employeeId,
      employeeName: '',
      date: today,
      localisation: '',
      depart: PointageLocation(
        time: time,
        lat: (payload['lat'] as num).toDouble(),
        lng: (payload['lng'] as num).toDouble(),
        adresse: payload['adresse'] as String?,
        photo: payload['photo'] as String?,
      ),
      status: PointageStatus.termine,
    );
    await _savePointageToLocal(pointage, SyncStatus.pending);
    return pointage;
  }

  Future<void> _savePointageToLocal(Pointage p, SyncStatus syncStatus) async {
    final now = DateTime.now().toIso8601String();
    await _db.db.insert(
      'pointages',
      {
        'id': p.id,
        'employee_id': p.employeeId,
        'employee_name': p.employeeName,
        'beneficiary_id': p.beneficiaryId,
        'date': p.date,
        'localisation': p.localisation,
        'json_data': jsonEncode(_pointageToJson(p)),
        'sync_status': syncStatus.name,
        'updated_at': now,
        'created_at': now,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> _savePointagesToLocal(List<Pointage> pointages) async {
    final batch = _db.db.batch();
    final now = DateTime.now().toIso8601String();
    for (final p in pointages) {
      batch.insert(
        'pointages',
        {
          'id': p.id,
          'employee_id': p.employeeId,
          'employee_name': p.employeeName,
          'beneficiary_id': p.beneficiaryId,
          'date': p.date,
          'localisation': p.localisation,
          'json_data': jsonEncode(_pointageToJson(p)),
          'sync_status': 'synced',
          'updated_at': now,
          'created_at': now,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  /// Réécrit le statut d'une anomalie résolue dans la copie locale du pointage.
  /// Les anomalies voyagent dans `json_data` : il faut relire la ligne, patcher
  /// l'entrée visée et réinsérer le pointage en préservant son `sync_status`.
  /// L'entrée est reconnue par son `id` ; une ligne locale plus ancienne (sans
  /// `id`, jamais persistée sous cette forme) est reconnue par (type, message)
  /// ; une anomalie inconnue localement est ajoutée, la copie restant fidèle
  /// au serveur.
  Future<void> _persistAnomalyResolution(
    String pointageId,
    PointageAnomaly updated,
  ) async {
    final rows = await _db.db.query(
      'pointages',
      where: 'id = ?',
      whereArgs: [pointageId],
      limit: 1,
    );
    if (rows.isEmpty) return;
    final p = _rowToPointage(rows.first);
    final anomalies = p.anomalies.map((a) {
      final sameId = a.id != null && a.id == updated.id;
      final sameShape =
          a.id == null && a.type == updated.type && a.message == updated.message;
      return (sameId || sameShape) ? updated : a;
    }).toList();
    if (!anomalies.any((a) => a.id == updated.id)) anomalies.add(updated);
    final rawStatus = rows.first['sync_status'] as String? ?? 'synced';
    final syncStatus =
        SyncStatus.values.asNameMap()[rawStatus] ?? SyncStatus.synced;
    await _savePointageToLocal(p.copyWith(anomalies: anomalies), syncStatus);
  }

  Pointage _rowToPointage(Map<String, dynamic> row) {
    final json = jsonDecode(row['json_data'] as String) as Map<String, dynamic>;
    return _jsonToPointage(json);
  }

  static Map<String, dynamic> _pointageToJson(Pointage p) {
    return {
      'id': p.id,
      'employeeId': p.employeeId,
      'employeeName': p.employeeName,
      'beneficiaryId': p.beneficiaryId,
      'date': p.date,
      'localisation': p.localisation,
      'arrivee': p.arrivee != null
          ? {
              'time': p.arrivee!.time,
              'lat': p.arrivee!.lat,
              'lng': p.arrivee!.lng,
              'adresse': p.arrivee!.adresse,
              'gpsPrecision': p.arrivee!.gpsPrecision,
              'signature': p.arrivee!.signature,
              'photo': p.arrivee!.photo,
              'beneficiaireSignature': p.arrivee!.beneficiaireSignature,
              'nomBeneficiaire': p.arrivee!.nomBeneficiaire,
            }
          : null,
      'depart': p.depart != null
          ? {
              'time': p.depart!.time,
              'lat': p.depart!.lat,
              'lng': p.depart!.lng,
              'adresse': p.depart!.adresse,
              'gpsPrecision': p.depart!.gpsPrecision,
              'signature': p.depart!.signature,
              'photo': p.depart!.photo,
              'beneficiaireSignature': p.depart!.beneficiaireSignature,
              'nomBeneficiaire': p.depart!.nomBeneficiaire,
            }
          : null,
      'status': p.status.name,
      'anomalies': p.anomalies
          .map((a) => {
                'id': a.id,
                'type': a.type,
                'message': a.message,
                'status': a.status.name,
                'detectedAt': a.detectedAt,
                'resolvedAt': a.resolvedAt,
                'resolvedBy': a.resolvedBy,
                'resolutionNote': a.resolutionNote,
              })
          .toList(),
    };
  }

  static Pointage _jsonToPointage(Map<String, dynamic> j) {
    final arr = j['arrivee'] as Map<String, dynamic>?;
    final dep = j['depart'] as Map<String, dynamic>?;
    final rawAnomalies = j['anomalies'] as List<dynamic>? ?? [];
    return Pointage(
      id: j['id'] as String,
      employeeId: (j['employeeId'] as String?) ?? '',
      employeeName: (j['employeeName'] as String?) ?? '',
      beneficiaryId: j['beneficiaryId'] as String?,
      date: (j['date'] as String?) ?? '',
      localisation: (j['localisation'] as String?) ?? '',
      arrivee: arr == null
          ? null
          : PointageLocation(
              time: (arr['time'] as String?) ?? '',
              lat: (arr['lat'] as num?)?.toDouble() ?? 0,
              lng: (arr['lng'] as num?)?.toDouble() ?? 0,
              adresse: arr['adresse'] as String?,
              gpsPrecision: (arr['gpsPrecision'] as num?)?.toDouble(),
              signature: arr['signature'] as String?,
              photo: arr['photo'] as String?,
              beneficiaireSignature: arr['beneficiaireSignature'] as String?,
              nomBeneficiaire: arr['nomBeneficiaire'] as String?,
            ),
      depart: dep == null
          ? null
          : PointageLocation(
              time: (dep['time'] as String?) ?? '',
              lat: (dep['lat'] as num?)?.toDouble() ?? 0,
              lng: (dep['lng'] as num?)?.toDouble() ?? 0,
              adresse: dep['adresse'] as String?,
              gpsPrecision: (dep['gpsPrecision'] as num?)?.toDouble(),
              signature: dep['signature'] as String?,
              photo: dep['photo'] as String?,
              beneficiaireSignature: dep['beneficiaireSignature'] as String?,
              nomBeneficiaire: dep['nomBeneficiaire'] as String?,
            ),
      anomalies: rawAnomalies
          .map((a) => PointageAnomaly(
                id: a['id'] as String?,
                type: (a['type'] as String?) ?? '',
                message: (a['message'] as String?) ?? '',
                status: _anomalyStatusFromName((a['status'] as String?) ?? ''),
                detectedAt: a['detectedAt'] as String?,
                resolvedAt: a['resolvedAt'] as String?,
                resolvedBy: a['resolvedBy'] as String?,
                resolutionNote: a['resolutionNote'] as String?,
              ))
          .toList(),
      status: _statusFromName((j['status'] as String?) ?? ''),
    );
  }

  static PointageStatus _statusFromName(String s) {
    switch (s) {
      case 'enCours':
        return PointageStatus.enCours;
      case 'termine':
        return PointageStatus.termine;
      case 'anomalie':
        return PointageStatus.anomalie;
      default:
        return PointageStatus.nonCommence;
    }
  }

  static PointageAnomalyStatus _anomalyStatusFromName(String s) {
    switch (s) {
      case 'resolue':
        return PointageAnomalyStatus.resolue;
      case 'justifiee':
        return PointageAnomalyStatus.justifiee;
      default:
        return PointageAnomalyStatus.ouverte;
    }
  }
}

final pointageRepositoryProvider = Provider<PointageRepository>((ref) {
  return PointageRepository(ref);
});

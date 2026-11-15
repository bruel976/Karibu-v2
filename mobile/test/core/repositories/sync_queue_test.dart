import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:karibu_dagoni/core/api/api_client.dart';
import 'package:karibu_dagoni/core/repositories/pointage_repository.dart';

/// File de synchronisation hors ligne.
///
/// Le bug corrigé ici : une opération refusée par le serveur (typiquement un
/// `404 POINTAGE_NOT_FOUND`) interrompait la boucle `syncPending`, restait en
/// file, et **bloquait indéfiniment tous les pointages enregistrés ensuite** —
/// des heures de travail jamais transmises.
///
/// `drainQueue` isole cette logique de SQLite et de HTTP, ce qui permet de la
/// tester sans dépendance : les opérations sont de simples objets et l'envoi est
/// une fonction que le test fait échouer à volonté.

/// Opération de file factice.
class _Op {
  _Op(this.name, {this.attempts = 0});
  final String name;
  final int attempts;
  @override
  String toString() => name;
}

/// Journal d'une passe, pour vérifier l'ordre et le sort de chaque opération.
class _Log {
  final sent = <String>[];
  final succeeded = <String>[];
  final counted = <String, int>{};
  final archived = <String>[];
}

Future<QueueDrainReport> _run(
  List<_Op> ops,
  _Log log, {
  required Object? Function(_Op op) failWith,
}) {
  return drainQueue<_Op, String>(
    operations: ops,
    attemptsOf: (op) => op.attempts,
    send: (op) async {
      log.sent.add(op.name);
      final error = failWith(op);
      if (error != null) throw error;
      return 'srv-${op.name}';
    },
    onSuccess: (op, result) async => log.succeeded.add(result),
    onCountAttempt: (op, attempts) async => log.counted[op.name] = attempts,
    onArchive: (op, attempts, error) async => log.archived.add(op.name),
  );
}

void main() {
  group('classifySyncFailure', () {
    test('une erreur réseau suspend la passe sans consommer de tentative', () {
      for (final error in <Object>[
        Exception('SocketException: Connection refused'),
        Exception('HandshakeException: bad certificate'),
        Exception('ClientException: Connection closed before full header'),
        TimeoutException('trop lent', const Duration(seconds: 20)),
      ]) {
        expect(
          classifySyncFailure(error, 0),
          SyncFailureAction.stopAndRetryLater,
          reason: '$error',
        );
      }
    });

    test('une indisponibilité passagère est traitée comme du réseau', () {
      for (final status in retryableHttpStatuses) {
        expect(
          classifySyncFailure(ApiError(status, 'X', ''), 2),
          SyncFailureAction.stopAndRetryLater,
          reason: 'HTTP $status',
        );
      }
    });

    test('un refus applicatif compte une tentative et laisse continuer', () {
      final refus = ApiError(404, 'POINTAGE_NOT_FOUND', 'Pointage introuvable');
      expect(classifySyncFailure(refus, 0),
          SyncFailureAction.countAttemptAndContinue);
      expect(classifySyncFailure(refus, 1),
          SyncFailureAction.countAttemptAndContinue);
    });

    test('après $maxSyncAttempts refus, l\'opération est archivée', () {
      final refus = ApiError(409, 'MISSION_EN_COURS', 'Mission déjà ouverte');
      expect(classifySyncFailure(refus, maxSyncAttempts - 1),
          SyncFailureAction.archive);
      expect(classifySyncFailure(refus, maxSyncAttempts + 5),
          SyncFailureAction.archive);
    });
  });

  group('isRetryableError', () {
    test('le message d\'un timeout du client HTTP est reconnu', () {
      // Garantit le point 5 : sans délai d'attente configuré, cette chaîne
      // n'apparaissait jamais et le repli hors ligne ne se déclenchait pas.
      expect(ApiClient.timeoutMessage.toLowerCase(), contains('timeout'));
      expect(
        isRetryableError(
            TimeoutException(ApiClient.timeoutMessage, ApiClient.writeTimeout)),
        isTrue,
      );
    });

    test('un refus métier n\'est pas réessayable', () {
      expect(isRetryableError(ApiError(404, 'POINTAGE_NOT_FOUND', '')), isFalse);
      expect(isRetryableError(ApiError(400, 'VALIDATION_ERROR', '')), isFalse);
      expect(isRetryableError(ApiError(403, 'FORBIDDEN', '')), isFalse);
      expect(isRetryableError(ApiError(500, 'INTERNAL', '')), isFalse);
    });

    test('une coupure réseau l\'est', () {
      expect(isRetryableError(ApiError(503, 'UNKNOWN', '')), isTrue);
      expect(isRetryableError(Exception('Failed host lookup: api.karibu')), isTrue);
      expect(isRetryableError(Exception('Network is unreachable')), isTrue);
    });
  });

  group('drainQueue', () {
    test('vide une file saine dans l\'ordre', () async {
      final log = _Log();
      final report = await _run(
        [_Op('arrivee'), _Op('depart')],
        log,
        failWith: (_) => null,
      );

      expect(log.sent, ['arrivee', 'depart']);
      expect(log.succeeded, ['srv-arrivee', 'srv-depart']);
      expect(report.succeeded, 2);
      expect(report.stopped, isFalse);
    });

    test('une opération refusée NE BLOQUE PAS les suivantes', () async {
      // Le cœur du BUG 1.
      final log = _Log();
      final report = await _run(
        [_Op('avant'), _Op('invalide'), _Op('apres')],
        log,
        failWith: (op) => op.name == 'invalide'
            ? ApiError(404, 'POINTAGE_NOT_FOUND', 'Pointage introuvable')
            : null,
      );

      expect(log.sent, ['avant', 'invalide', 'apres'],
          reason: 'la file doit être parcourue jusqu\'au bout');
      expect(log.succeeded, ['srv-avant', 'srv-apres']);
      expect(log.counted, {'invalide': 1});
      expect(log.archived, isEmpty);
      expect(report.succeeded, 2);
      expect(report.retried, 1);
      expect(report.stopped, isFalse);
    });

    test('plusieurs refus successifs ne bloquent rien non plus', () async {
      final log = _Log();
      final report = await _run(
        [_Op('ko1'), _Op('ok1'), _Op('ko2'), _Op('ok2')],
        log,
        failWith: (op) => op.name.startsWith('ko')
            ? ApiError(422, 'VALIDATION_ERROR', 'Charge utile invalide')
            : null,
      );

      expect(log.sent, ['ko1', 'ok1', 'ko2', 'ok2']);
      expect(log.succeeded, ['srv-ok1', 'srv-ok2']);
      expect(report.retried, 2);
      expect(report.succeeded, 2);
    });

    test('une erreur réseau arrête la passe pour préserver l\'ordre', () async {
      // Ici l'arrêt est voulu : un départ ne doit jamais partir avant l'arrivée
      // qui le précède dans la file.
      final log = _Log();
      final report = await _run(
        [_Op('arrivee'), _Op('depart')],
        log,
        failWith: (op) => op.name == 'arrivee'
            ? Exception('SocketException: Connection reset by peer')
            : null,
      );

      expect(log.sent, ['arrivee'], reason: 'le départ ne doit pas être tenté');
      expect(log.succeeded, isEmpty);
      expect(log.counted, isEmpty, reason: 'aucune tentative consommée');
      expect(report.stopped, isTrue);
      expect(report.succeeded, 0);
    });

    test('une opération épuisée est archivée, pas laissée en file', () async {
      final log = _Log();
      final report = await _run(
        [
          _Op('epuisee', attempts: maxSyncAttempts - 1),
          _Op('suivante'),
        ],
        log,
        failWith: (op) => op.name == 'epuisee'
            ? ApiError(404, 'POINTAGE_NOT_FOUND', 'Pointage introuvable')
            : null,
      );

      expect(log.archived, ['epuisee']);
      expect(log.counted, isEmpty);
      expect(log.succeeded, ['srv-suivante'],
          reason: 'l\'archivage ne doit pas interrompre la file');
      expect(report.archived, 1);
      expect(report.succeeded, 1);
      expect(report.stopped, isFalse);
    });

    test('une opération illisible en file est comptée puis dépassée', () async {
      final log = _Log();
      final report = await _run(
        [_Op('corrompue'), _Op('saine')],
        log,
        failWith: (op) => op.name == 'corrompue'
            ? const FormatException('Opération illisible en file locale')
            : null,
      );

      expect(log.succeeded, ['srv-saine']);
      expect(report.retried, 1);
      expect(report.stopped, isFalse);
    });

    test('file vide : passe neutre', () async {
      final log = _Log();
      final report = await _run(const [], log, failWith: (_) => null);
      expect(log.sent, isEmpty);
      expect(report.succeeded, 0);
      expect(report.stopped, isFalse);
    });
  });
}

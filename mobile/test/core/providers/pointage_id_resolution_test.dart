import 'package:flutter_test/flutter_test.dart';

import 'package:karibu_dagoni/core/models/pointage.dart';
import 'package:karibu_dagoni/core/providers/pointage_provider.dart';
import 'package:karibu_dagoni/core/repositories/pointage_repository.dart';

/// Résolution de l'identifiant du pointage à clôturer.
///
/// Enjeu : envoyer au serveur un identifiant qu'il ne connaît pas
/// (`local-…` d'un enregistrement hors ligne, `partial-…` reconstruit depuis le
/// résumé mensuel) déclenche un `404 POINTAGE_NOT_FOUND` qui, avant correction,
/// bloquait définitivement la file de synchronisation.
Pointage _p(
  String id, {
  required String date,
  PointageStatus status = PointageStatus.enCours,
  bool withDepart = false,
}) =>
    Pointage(
      id: id,
      employeeId: 'emp-1',
      employeeName: 'Ali Bacar',
      date: date,
      localisation: 'Mamoudzou',
      arrivee: const PointageLocation(time: '08:00', lat: -12.78, lng: 45.22),
      depart: withDepart
          ? const PointageLocation(time: '17:00', lat: -12.78, lng: 45.22)
          : null,
      status: status,
    );

void main() {
  const today = '2026-07-30';

  group('isSyntheticPointageId', () {
    test('reconnaît les deux familles d\'identifiants fabriqués', () {
      expect(isSyntheticPointageId('local-1753000000000'), isTrue);
      expect(isSyntheticPointageId('partial-2026-07-30-0'), isTrue);
    });

    test('laisse passer un ObjectId Mongo', () {
      expect(isSyntheticPointageId('66a4f1c2e5b9a10f4c8d1234'), isFalse);
      expect(isSyntheticPointageId(''), isFalse);
    });
  });

  group('resolveOpenPointageId', () {
    test('renvoie l\'identifiant serveur d\'une mission ouverte du jour', () {
      final id = resolveOpenPointageId(
        [_p('66a4f1c2e5b9a10f4c8d1234', date: today)],
        today,
      );
      expect(id, '66a4f1c2e5b9a10f4c8d1234');
    });

    test('ignore un placeholder hors ligne « local- »', () {
      // Régression du BUG 1 : ce cas renvoyait 'local-1753000000000',
      // provoquait un 404 puis gelait toute la file.
      final id = resolveOpenPointageId(
        [_p('local-1753000000000', date: today)],
        today,
      );
      expect(id, isNull);
    });

    test('ignore une ligne reconstruite « partial- »', () {
      final id = resolveOpenPointageId(
        [_p('partial-2026-07-30-0', date: today)],
        today,
      );
      expect(id, isNull);
    });

    test('préfère l\'identifiant serveur quand les deux coexistent', () {
      final id = resolveOpenPointageId(
        [
          _p('local-1753000000000', date: today),
          _p('partial-2026-07-30-0', date: today),
          _p('66a4f1c2e5b9a10f4c8d1234', date: today),
        ],
        today,
      );
      expect(id, '66a4f1c2e5b9a10f4c8d1234');
    });

    test('ignore un autre jour civil', () {
      final id = resolveOpenPointageId(
        [_p('66a4f1c2e5b9a10f4c8d1234', date: '2026-07-29')],
        today,
      );
      expect(id, isNull);
    });

    test('ignore un pointage déjà clôturé', () {
      final id = resolveOpenPointageId(
        [
          _p('66a4f1c2e5b9a10f4c8d1234',
              date: today, status: PointageStatus.termine, withDepart: true),
        ],
        today,
      );
      expect(id, isNull);
    });

    test('ignore un pointage qui a déjà un départ, même marqué en cours', () {
      final id = resolveOpenPointageId(
        [_p('66a4f1c2e5b9a10f4c8d1234', date: today, withDepart: true)],
        today,
      );
      expect(id, isNull);
    });

    test('accepte un pointage en anomalie sans départ', () {
      final id = resolveOpenPointageId(
        [
          _p('66a4f1c2e5b9a10f4c8d1234',
              date: today, status: PointageStatus.anomalie),
        ],
        today,
      );
      expect(id, '66a4f1c2e5b9a10f4c8d1234');
    });

    test('liste vide', () {
      expect(resolveOpenPointageId(const [], today), isNull);
    });
  });

  group('resolvePendingDepartId', () {
    test('substitue l\'identifiant réel dès que l\'arrivée est acceptée', () {
      final resolved = {'local-1753000000000': '66a4f1c2e5b9a10f4c8d1234'};
      expect(
        resolvePendingDepartId('local-1753000000000', resolved),
        '66a4f1c2e5b9a10f4c8d1234',
      );
    });

    test('efface un placeholder non résolu plutôt que de l\'envoyer', () {
      expect(resolvePendingDepartId('local-1753000000000', {}), isNull);
      expect(resolvePendingDepartId('partial-2026-07-30-0', {}), isNull);
    });

    test('conserve un identifiant serveur tel quel', () {
      expect(
        resolvePendingDepartId('66a4f1c2e5b9a10f4c8d1234', {}),
        '66a4f1c2e5b9a10f4c8d1234',
      );
    });

    test('null reste null (le serveur résout par la date)', () {
      expect(resolvePendingDepartId(null, {}), isNull);
    });
  });
}

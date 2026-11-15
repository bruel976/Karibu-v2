import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/pointage.dart';
import '../repositories/pointage_repository.dart';
import '../services/sync_engine.dart';
import '../utils/civil_time.dart';
import 'auth_provider.dart';
import 'employee_provider.dart';

/// Jour du travail : le jour **civil de Mayotte**, pas celui de l'appareil.
///
/// `Pointage.date` est calculé par le serveur en heure de Mayotte. Comparer à un
/// jour dérivé du fuseau du téléphone fait rater la mission en cours (« aucune
/// mission » alors qu'une arrivée existe), l'employé repointe, et le serveur
/// répond `409 DUPLICATE_RESOURCE` (« Une mission est déjà en cours pour cet
/// employé aujourd'hui. »).
String _today() => civilDay();

/// Identifiant du pointage ouvert à clôturer parmi [pointages], pour le jour
/// civil [today], ou `null` si aucun n'est utilisable côté serveur.
///
/// Les identifiants synthétiques (`local-`, `partial-`) sont écartés : le
/// serveur ne les connaît pas (`pointage_id` attend un uuid et la validation
/// renverrait 422). Renvoyer `null` est le bon comportement — le serveur résout
/// alors la mission ouverte de l'employé, et le dépôt hors ligne prend le
/// relais si l'arrivée n'a pas encore été transmise.
String? resolveOpenPointageId(List<Pointage> pointages, String today) {
  for (final p in pointages) {
    if (p.date == today &&
        (p.status == PointageStatus.enCours ||
            p.status == PointageStatus.anomalie) &&
        p.depart == null &&
        !isSyntheticPointageId(p.id)) {
      return p.id;
    }
  }
  return null;
}

/// Synchronous-shape `Notifier<List<Pointage>>` so that all the existing
/// widgets that do `ref.watch(pointagesProvider)` (admin screens, feuille,
/// signature, etc.) keep working unchanged.
///
/// Now backed by PointageRepository for offline-first behavior.
class PointagesController extends Notifier<List<Pointage>> {
  @override
  List<Pointage> build() {
    final auth = ref.watch(authProvider);
    final isAuthenticated =
        auth.whenOrNull(data: (s) => s.authenticated) ?? false;
    if (isAuthenticated) {
      Future.microtask(refresh);
    }
    return const [];
  }

  /// Refresh pointages: loads from local cache first, then syncs with API.
  Future<void> refresh() async {
    final repo = ref.read(pointageRepositoryProvider);

    // Load from local cache immediately
    final cached = await repo.getMonthPointages();
    if (cached.isNotEmpty) {
      state = cached;
    }

    // Then try to refresh from API
    final fresh = await repo.refreshFromApi();
    if (fresh.isNotEmpty) {
      state = fresh;
    }
  }

  /// Record arrivée via the offline-first repository.
  ///
  /// [arrivalCapturedTime] / [arrivalCapturedDate] sont l'heure et la date
  /// civiles de Mayotte affichées à l'écran au moment de la validation : le
  /// repository les fige et les rejoue telles quelles si le pointage part en
  /// file hors ligne (règle de retard côté serveur).
  Future<Pointage> startArrivee({
    required double lat,
    required double lng,
    String? adresse,
    PointageSignatures? signatures,
    String? photoBase64,
    String? beneficiaryId,
    String? arrivalCapturedTime,
    String? arrivalCapturedDate,
    DateTime? timestamp,
  }) async {
    final repo = ref.read(pointageRepositoryProvider);
    final auth = ref.read(authProvider).whenOrNull(data: (s) => s);
    final employeeId = auth?.userId ?? '';

    final p = await repo.recordArrivee(
      lat: lat,
      lng: lng,
      adresse: adresse,
      signatureBase64: _nonEmpty(signatures?.employeBase64),
      photoBase64: _nonEmpty(photoBase64),
      beneficiaryId: beneficiaryId,
      arrivalCapturedTime: arrivalCapturedTime,
      arrivalCapturedDate: arrivalCapturedDate,
      employeeId: employeeId,
      timestamp: timestamp,
    );
    _mergePointage(p, signatures: signatures, isArrivee: true);
    return p;
  }

  /// Record départ via the offline-first repository.
  Future<Pointage> endDepart({
    String? pointageId,
    required double lat,
    required double lng,
    String? adresse,
    PointageSignatures? signatures,
    String? beneficiaryId,
    DateTime? timestamp,
  }) async {
    final id = pointageId ?? resolveOpenPointageId(state, _today());

    final repo = ref.read(pointageRepositoryProvider);
    final auth = ref.read(authProvider).whenOrNull(data: (s) => s);
    final employeeId = auth?.userId ?? '';

    final p = await repo.recordDepart(
      pointageId: id,
      lat: lat,
      lng: lng,
      adresse: adresse,
      signatureBase64: _nonEmpty(signatures?.employeBase64),
      beneficiaryId: beneficiaryId,
      employeeId: employeeId,
      timestamp: timestamp,
    );
    _mergePointage(p, signatures: signatures, isArrivee: false);
    return p;
  }

  static String? _nonEmpty(String? s) => (s != null && s.isNotEmpty) ? s : null;

  void _mergePointage(
    Pointage incoming, {
    PointageSignatures? signatures,
    required bool isArrivee,
  }) {
    final next = [...state];
    next.removeWhere((p) =>
        p.id == incoming.id ||
        (p.id.startsWith('partial-') &&
            p.employeeId == incoming.employeeId &&
            p.date == incoming.date));
    final merged = Pointage(
      id: incoming.id,
      employeeId: incoming.employeeId,
      employeeName: incoming.employeeName,
      date: incoming.date,
      localisation: incoming.localisation,
      arrivee: incoming.arrivee,
      depart: incoming.depart,
      arriveeSignatures: isArrivee ? signatures : null,
      departSignatures: !isArrivee ? signatures : null,
      status: incoming.status,
    );
    state = [merged, ...next];
  }
}

final pointagesProvider =
    NotifierProvider<PointagesController, List<Pointage>>(
        PointagesController.new);

/// Nombre de pointages définitivement refusés par le serveur et archivés hors
/// de la file de synchronisation. Non nul, il doit être signalé à l'employé :
/// ces pointages n'entreront pas en paie et doivent être ressaisis.
final failedSyncCountProvider = FutureProvider<int>((ref) async {
  // Réévalué à chaque fin de passe de synchronisation.
  ref.watch(syncStateProvider);
  return ref.read(pointageRepositoryProvider).getFailedCount();
});

final employeePointagesProvider =
    Provider.family<List<Pointage>, String>((ref, empId) {
  final list = ref.watch(pointagesProvider);
  final filtered = list.where((p) => p.employeeId == empId).toList();
  filtered.sort((a, b) => b.date.compareTo(a.date));
  return filtered;
});

/// Returns the active (enCours/anomalie) pointage for today, or null if none.
final todayPointageProvider =
    Provider.family<Pointage?, String>((ref, empId) {
  final today = _today();
  final list = ref.watch(pointagesProvider);
  for (final p in list) {
    if (p.employeeId == empId &&
        p.date == today &&
        (p.status == PointageStatus.enCours ||
            p.status == PointageStatus.anomalie)) {
      return p;
    }
  }
  return null;
});

/// Multi-pointage: all today's pointages for the employee.
final todayPointagesProvider =
    Provider.family<List<Pointage>, String>((ref, empId) {
  final today = _today();
  final list = ref.watch(pointagesProvider);
  return list.where((p) => p.employeeId == empId && p.date == today).toList();
});

final todayStatusProvider =
    Provider.family<PointageStatus, String>((ref, empId) {
  final active = ref.watch(todayPointageProvider(empId));
  if (active != null) return active.status;
  // No active mission — ready for a new arrivée
  return PointageStatus.nonCommence;
});

String _normalizePhone(String s) => s.replaceAll(RegExp(r'\s+'), '');

final currentEmployeeIdProvider = Provider<String>((ref) {
  final session = ref.watch(authProvider).whenOrNull(data: (s) => s);
  // Prefer the authenticated userId from the API.
  if (session?.userId != null) return session!.userId!;
  final employees = ref.watch(employeesProvider).value ?? const [];
  final phone = session?.phone;
  if (phone != null) {
    final np = _normalizePhone(phone);
    for (final e in employees) {
      if (_normalizePhone(e.phone) == np) return e.id;
    }
  }
  return employees.isNotEmpty ? employees.first.id : '1';
});

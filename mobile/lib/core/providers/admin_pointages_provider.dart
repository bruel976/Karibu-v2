import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_providers.dart';
import '../models/pointage.dart';
import '../repositories/pointage_repository.dart';

/// All pointages of the current tenant, fetched from `GET /pointages/`.
/// This is the admin/manager view — distinct from `pointagesProvider`
/// which only contains the authenticated user's own timesheet.
final adminPointagesProvider =
    FutureProvider.autoDispose<List<Pointage>>((ref) async {
  final api = await ref.watch(adminApiProvider.future);
  return api.listPointages();
});

/// Fiche détail complète d'un pointage (`GET /pointages/{id}`) : modèle complet
/// — signatures, photos, précision GPS. La relation `anomalies` (avec les
/// champs de résolution `status`, `resolution_note`…) figure aussi dans les
/// listes ; la fiche reste la source des médias et des données les plus à
/// jour. Un identifiant synthétique (`local-`, `partial-`) n'existe pas côté
/// serveur : le provider échoue et l'écran retombe sur ses données de liste.
final pointageDetailProvider =
    FutureProvider.autoDispose.family<Pointage, String>((ref, id) async {
  if (isSyntheticPointageId(id)) {
    throw StateError('Identifiant local — fiche serveur indisponible');
  }
  final api = await ref.watch(pointageApiProvider.future);
  return api.getPointage(id);
});

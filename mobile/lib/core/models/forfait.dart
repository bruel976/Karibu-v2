import 'package:flutter/material.dart';

/// Un forfait de la grille serveur (table `plans`).
///
/// Il n'existe volontairement **aucun** catalogue figé côté mobile : un super
/// admin peut créer un forfait avec n'importe quel identifiant
/// (`^[a-z0-9_-]+$`), un prix et des quotas libres, et il devient immédiatement
/// assignable. La seule source de vérité est `GET /plans` — qui, pour un super
/// admin, renvoie aussi les forfaits désactivés afin que l'historique reste
/// affichable.
class Forfait {
  /// Identifiant serveur (clé primaire textuelle). Jamais interprété comme un
  /// membre d'une liste fermée.
  final String id;
  final String nom;

  /// Prix mensuel en euros entiers (`monthly_price` est rendu en chaîne à deux
  /// décimales par l'API : on l'arrondit pour l'affichage). `0` signifie « sur
  /// devis » côté backend.
  final int prix;

  /// `null` : la grille Laravel ne porte plus de quota d'employés — on préfère
  /// ne rien afficher plutôt qu'un quota inventé (cf. [ForfaitCatalog.maxEmployesFor]).
  final int? maxEmployes;
  final int? admins;

  final String description;
  final bool actif;

  /// La grille Laravel n'a pas d'ordre d'affichage : toujours `0`, le tri
  /// retombe alors sur le nom.
  final int ordre;

  const Forfait({
    required this.id,
    required this.nom,
    this.prix = 0,
    this.maxEmployes,
    this.admins,
    this.description = '',
    this.actif = true,
    this.ordre = 0,
  });

  factory Forfait.fromJson(Map<String, dynamic> j) {
    final id = ((j['id'] as String?) ?? '').trim();
    final nom = ((j['name'] as String?) ?? '').trim();
    return Forfait(
      id: id,
      nom: nom.isNotEmpty ? nom : forfaitFallbackLabel(id),
      prix: _euros(j['monthly_price']),
      description: (j['description'] as String?) ?? '',
      actif: (j['is_active'] as bool?) ?? true,
    );
  }

  /// `monthly_price` est sérialisé en chaîne décimale ("29.00") : on lit en
  /// numérique et on arrondit pour l'affichage en euros entiers.
  static int _euros(dynamic raw) =>
      raw == null ? 0 : (num.tryParse('$raw') ?? 0).round();

  String get prixLabel => prix > 0 ? '$prix €/mois' : 'Sur devis';
}

/// Index `id -> Forfait` construit depuis `GET /plans`.
///
/// Sert à croiser l'identifiant porté par un [Tenant] (`plan_id`) avec les
/// métadonnées du catalogue. Toutes les lectures échouent en `null` plutôt
/// qu'en repli sur un autre forfait.
class ForfaitCatalog {
  const ForfaitCatalog._(this._byId);

  /// Catalogue vide : état utilisé tant que `GET /plans` n'a pas répondu, ou
  /// quand l'appel a échoué. L'UI doit alors masquer les informations qu'elle
  /// ne peut pas connaître (quota, prix), pas les deviner.
  static const empty = ForfaitCatalog._(<String, Forfait>{});

  final Map<String, Forfait> _byId;

  factory ForfaitCatalog.fromList(List<Map<String, dynamic>> raw) {
    final map = <String, Forfait>{};
    for (final j in raw) {
      final f = Forfait.fromJson(j);
      if (f.id.isEmpty) continue;
      map[f.id] = f;
    }
    return ForfaitCatalog._(map);
  }

  bool get isEmpty => _byId.isEmpty;
  bool get isNotEmpty => _byId.isNotEmpty;

  /// Forfait connu pour ce slug, ou `null`.
  Forfait? operator [](String id) => _byId[id];

  /// Tous les forfaits (actifs et désactivés), triés comme côté serveur.
  List<Forfait> get all {
    final list = _byId.values.toList()
      ..sort((a, b) {
        final c = a.ordre.compareTo(b.ordre);
        return c != 0 ? c : a.nom.compareTo(b.nom);
      });
    return list;
  }

  /// Forfaits proposables à un tenant : uniquement les actifs.
  List<Forfait> get assignables => all.where((f) => f.actif).toList();

  /// Libellé affichable pour un slug.
  ///
  /// Jamais de repli sur un autre forfait : un slug absent du catalogue est
  /// rendu tel quel (humanisé), ce qui reste lisible et diagnosticable.
  String labelFor(String id) => _byId[id]?.nom ?? forfaitFallbackLabel(id);

  /// Quota d'employés du forfait, ou `null` si le forfait est inconnu du
  /// catalogue (ou ne porte pas de quota). L'appelant doit alors n'afficher
  /// aucun dénominateur plutôt qu'un quota faux.
  int? maxEmployesFor(String id) => _byId[id]?.maxEmployes;

  /// `true` seulement si le forfait est connu ET désactivé. Un forfait inconnu
  /// rend `false` : on ne prétend pas savoir.
  bool isInactive(String id) {
    final f = _byId[id];
    return f != null && !f.actif;
  }
}

/// Libellé de secours pour un slug absent du catalogue (forfait supprimé, ou
/// catalogue pas encore chargé). Ne fabrique aucune donnée : le slug est juste
/// rendu lisible.
String forfaitFallbackLabel(String id) {
  final slug = id.trim();
  if (slug.isEmpty) return 'Aucun forfait';
  final words =
      slug.split(RegExp(r'[-_\s]+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return slug;
  return words
      .map((w) => w[0].toUpperCase() + w.substring(1))
      .join(' ');
}

/// Palette « Karibu Dagoni » : couleurs de catégorie déterministes, volontairement
/// indépendantes du thème (elles identifient un forfait, pas un statut), comme
/// les pastilles de répartition du Web. Utilisées en aplat 15 % + texte en
/// couleur pleine par les écrans qui les affichent.
const _forfaitPalette = <Color>[
  Color(0xFF2F638F), // bleu lagune
  Color(0xFF186F4D), // vert
  Color(0xFF5D4387), // violet
  Color(0xFF903A33), // rouge brique
  Color(0xFF73829C), // gris bleu
  Color(0xFF1D4F80), // bleu profond
  Color(0xFF176B4A), // vert profond
  Color(0xFF5B3F85), // violet profond
];

/// Couleur de badge dérivée du slug, de façon stable et déterministe.
///
/// Remplace les anciens `switch` sur quatre littéraux : tous les forfaits sont
/// traités pareil, et le même slug reçoit la même couleur dans tous les écrans.
Color forfaitColor(String id) {
  final slug = id.trim();
  // Un slug vide retombe sur le gris bleu (neutre de la palette).
  if (slug.isEmpty) return _forfaitPalette[4];
  var h = 0;
  for (final c in slug.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return _forfaitPalette[h % _forfaitPalette.length];
}

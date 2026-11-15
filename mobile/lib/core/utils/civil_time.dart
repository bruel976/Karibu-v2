/// Date et heure **civiles** — le calendrier vécu par les utilisateurs à Mayotte.
///
/// Miroir côté mobile de `api/src/config/timezone.ts`. Les deux fichiers doivent
/// rester alignés : si le décalage change d'un côté, il change de l'autre.
///
/// Pourquoi ce module existe
/// -------------------------
/// Un `DateTime` Dart est soit un **instant** (`isUtc == true`, ou un instant
/// exprimé dans le fuseau de l'appareil), soit — quand on l'écrit à la main
/// comme `DateTime(2026, 7, 30)` — un simple triplet calendaire interprété dans
/// le fuseau de l'appareil. Le produit a besoin de valeurs *civiles* : « quel
/// jour sommes-nous » (`Pointage.date`, 'YYYY-MM-DD') et « à quelle heure »
/// (`Pointage.arrivee.time`, 'HH:mm').
///
/// Le backend calcule désormais ces deux champs en heure civile de Mayotte. Si
/// le client les recalcule dans le fuseau de l'appareil, les deux ne parlent
/// plus du même jour : un téléphone resté sur `Europe/Paris` (UTC+1/+2) affiche
/// « aucune mission » alors qu'une arrivée existe, l'employé repointe, et le
/// serveur répond `409 MISSION_EN_COURS`. Sur les bornes de rapport, un jour de
/// décalage fait disparaître des heures d'une feuille de paie.
///
/// Pourquoi PAS le fuseau de l'appareil
/// ------------------------------------
/// Le fuseau d'un téléphone est réglable par l'utilisateur, peut rester sur
/// celui d'un vol précédent, ou suivre un opérateur mal configuré. L'employé,
/// lui, est à Mayotte : c'est l'heure de Mayotte qui fait foi. Les fonctions
/// ci-dessous décalent l'instant puis lisent ses champs **UTC** : le résultat
/// est donc identique quel que soit le fuseau de l'appareil, ce que les tests
/// de `test/core/utils/civil_time_test.dart` vérifient.
///
/// Pourquoi un décalage fixe plutôt qu'une base de fuseaux
/// ------------------------------------------------------
/// Mayotte est à UTC+3 en permanence et n'a jamais pratiqué l'heure d'été. Un
/// décalage constant est donc exact, déterministe, et n'ajoute aucune
/// dépendance (`pubspec.yaml` n'embarque que `intl`, qui ne fournit pas de base
/// de fuseaux). Si le produit devait un jour couvrir un territoire à heure
/// d'été, il faudrait remplacer les fonctions de ce fichier par le paquet
/// `timezone` avec un fuseau IANA par tenant — **c'est le seul point à
/// modifier**, aucun appelant ne manipule le décalage directement.
///
/// Ce que ce module ne concerne PAS
/// -------------------------------
/// - Les **instants** (`timestamp` envoyé au serveur, `created_at` SQLite,
///   horodatages de session) restent en UTC : un instant n'a pas de fuseau.
/// - Le calcul de durée de `Pointage.dureeMinutes`, qui soustrait deux chaînes
///   'HH:mm' déjà civiles : purement lexical, sans fuseau, déjà correct.
library;

/// Décalage de Mayotte : UTC+3, constant toute l'année (aucune heure d'été).
const int mayotteUtcOffsetMinutes = 180;

/// Nom de fuseau IANA correspondant, pour la documentation et les libellés.
const String mayotteTimeZone = 'Indian/Mayotte';

const Duration _offset = Duration(minutes: mayotteUtcOffsetMinutes);

/// Décale l'instant du décalage de Mayotte, de sorte que les accesseurs du
/// `DateTime` renvoyé (qui est en UTC) portent les composantes civiles
/// mahoraises. L'objet renvoyé ne représente plus un instant valide : il ne
/// sert qu'à lire des composantes.
DateTime _civilParts(DateTime? instant) =>
    (instant ?? DateTime.now()).toUtc().add(_offset);

String _pad2(int v) => v.toString().padLeft(2, '0');

// ─── Lecture d'un instant en heure civile de Mayotte ────────────────────────

/// Jour civil à Mayotte, 'YYYY-MM-DD'. Comparable directement à `Pointage.date`.
String civilDay([DateTime? instant]) {
  final p = _civilParts(instant);
  return '${p.year.toString().padLeft(4, '0')}-${_pad2(p.month)}-${_pad2(p.day)}';
}

/// Heure civile à Mayotte, 'HH:mm'. Comparable à `PointageLocation.time`.
String civilTime([DateTime? instant]) {
  final p = _civilParts(instant);
  return '${_pad2(p.hour)}:${_pad2(p.minute)}';
}

/// Mois civil à Mayotte, 'YYYY-MM'.
String civilMonth([DateTime? instant]) => civilDay(instant).substring(0, 7);

/// Heure civile à Mayotte, 0–23.
int civilHour([DateTime? instant]) => _civilParts(instant).hour;

/// Minute civile à Mayotte, 0–59.
int civilMinute([DateTime? instant]) => _civilParts(instant).minute;

/// Jour de la semaine civil à Mayotte, avec la convention Dart :
/// 1 = lundi … 7 = dimanche (`DateTime.monday` … `DateTime.sunday`).
int civilWeekday([DateTime? instant]) => _civilParts(instant).weekday;

// ─── Jour civil comme valeur calendaire manipulable ─────────────────────────

/// Jour civil de Mayotte sous forme de `DateTime` **calendaire** : minuit dans
/// le fuseau de l'appareil, comme `DateTime.parse('2026-07-30')`.
///
/// Ce n'est **pas** un instant et il ne doit jamais être envoyé au serveur ni
/// converti en UTC. Il sert à l'arithmétique de calendrier et à l'affichage,
/// et reste cohérent avec les `DateTime.parse(p.date)` du reste du code.
DateTime civilDate([DateTime? instant]) {
  final p = _civilParts(instant);
  return DateTime(p.year, p.month, p.day);
}

/// Premier jour du mois civil courant à Mayotte, en valeur calendaire.
DateTime civilMonthStart([DateTime? instant]) {
  final p = _civilParts(instant);
  return DateTime(p.year, p.month);
}

/// Formate une valeur calendaire (cf. [civilDate]) en 'YYYY-MM-DD'.
String formatCalendarDay(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-${_pad2(day.month)}-${_pad2(day.day)}';

/// Formate une valeur calendaire (cf. [civilDate]) en 'YYYY-MM'.
String formatCalendarMonth(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-${_pad2(day.month)}';

// ─── Écriture : heure murale choisie → instant réel ─────────────────────────

/// Instant réel correspondant à une heure **murale de Mayotte**.
///
/// C'est la fonction à utiliser quand l'utilisateur saisit une date et une
/// heure : ce qu'il tape est de l'heure de Mayotte, pas de l'heure de son
/// téléphone. Exemple : 30/07/2026 08:00 à Mayotte vaut `2026-07-30T05:00:00Z`,
/// quel que soit le fuseau de l'appareil.
DateTime instantFromCivil(
  int year,
  int month,
  int day, [
  int hour = 0,
  int minute = 0,
]) =>
    DateTime.utc(year, month, day, hour, minute).subtract(_offset);

/// Variante de [instantFromCivil] prenant une valeur calendaire (cf.
/// [civilDate]) et une heure murale mahoraise.
DateTime instantFromCalendarDay(DateTime day, {int hour = 0, int minute = 0}) =>
    instantFromCivil(day.year, day.month, day.day, hour, minute);

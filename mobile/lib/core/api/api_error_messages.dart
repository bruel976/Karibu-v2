// Traduction des codes d'erreur de l'API en messages destinés à l'utilisateur
// final — un employé sur le terrain, pas un intégrateur.
//
// RÈGLE DE DÉCISION (implémentée par `userMessageForError`) :
//
// 1. Erreur qui n'est pas une `ApiError` (réseau coupé, hôte injoignable, JSON
//    illisible) → `kNetworkErrorMessage`. Le `toString()` d'une exception Dart
//    n'est jamais présentable.
// 2. `VALIDATION_FAILED` avec `details` → message recomposé champ par champ
//    (`validationErrorMessage`) : le message serveur est toujours le générique
//    « Les données envoyées sont invalides. », l'utile est dans les détails.
// 3. Code présent dans `_alwaysOverride` → le message du catalogue GAGNE contre
//    le serveur. Ces codes-là, et seulement ceux-là, ont un message serveur
//    inexploitable : il fuit un détail d'infrastructure (`OTP_STUB_FORBIDDEN`
//    cite `NODE_ENV` et le fournisseur OTP à configurer), il est écrit pour un
//    développeur (`RATE_LIMITED` parle de « requêtes ») ou il ne dit rien
//    (`VALIDATION_FAILED` sans détails).
// 4. Sinon, le message du serveur est PRÉFÉRÉ dès qu'il est non vide. Il est
//    déjà en français, contextuel, et souvent plus précis que tout texte figé
//    côté client (« Aucun compte associé à cet email » vs. « à ce numéro »).
//    Le remplacer systématiquement ferait perdre de l'information.
// 5. À défaut de message serveur, repli sur le catalogue, puis sur
//    `kGenericErrorMessage`.

import 'api_client.dart';

/// Messages de repli (et d'écrasement pour [_alwaysOverride]) par code d'erreur.
const Map<String, String> kApiErrorMessages = {
  // --- Flux OTP ---
  'OTP_TOO_MANY_ATTEMPTS':
      'Trop de codes erronés. Ce code ne fonctionne plus : demandez un nouveau code.',
  'OTP_EXPIRED':
      'Ce code n’est plus valable. Demandez un nouveau code pour continuer.',
  'INVALID_OTP':
      'Code incorrect. Vérifiez les 6 chiffres reçus et saisissez-les à nouveau.',

  // Écrasé volontairement : le message serveur cite NODE_ENV et le fournisseur
  // OTP à configurer. L'utilisateur n'y peut rien et n'a pas à le savoir.
  'OTP_STUB_FORBIDDEN':
      'L’envoi de code est momentanément indisponible. Contactez votre '
          'responsable ou réessayez plus tard.',

  // --- Limitation de débit ---
  // Écrasé volontairement : « Trop de requêtes » est du vocabulaire technique.
  'RATE_LIMITED':
      'Trop d’essais depuis cet appareil. Patientez quelques minutes avant de réessayer.',

  // --- Validation ---
  // Le message serveur (« Les données envoyées sont invalides. ») ne dit pas
  // quel champ corriger : quand `details` est présent, `userMessageForError`
  // le remplace par un message construit champ par champ (cf.
  // `validationErrorMessage`). Ce texte ne sert que de repli sans détails.
  'VALIDATION_FAILED':
      'Certains champs sont invalides. Vérifiez votre saisie puis réessayez.',

  // --- Compte et identifiants ---
  'USER_NOT_FOUND':
      'Aucun compte ne correspond à ces informations. Vérifiez votre saisie ou '
          'contactez votre responsable.',
  'USER_INACTIVE':
      'Votre compte est désactivé. Contactez votre responsable pour le réactiver.',
  'EMAIL_NOT_UNIQUE':
      'Cet email est utilisé par plusieurs comptes. Connectez-vous avec votre '
          'numéro de téléphone ou contactez votre responsable.',
  'INVALID_CREDENTIALS':
      'Identifiants incorrects. Vérifiez votre saisie et réessayez.',
};

/// Codes dont le message serveur ne doit jamais atteindre l'utilisateur.
const Set<String> _alwaysOverride = {
  'OTP_STUB_FORBIDDEN',
  'RATE_LIMITED',
  // Message serveur toujours identique (« Les données envoyées sont
  // invalides. »), sans information : le détail est dans `details`.
  'VALIDATION_FAILED',
};

const String kGenericErrorMessage =
    'Une erreur est survenue. Veuillez réessayer.';

const String kNetworkErrorMessage =
    'Connexion impossible. Vérifiez votre connexion internet puis réessayez.';

/// Libellés français des champs que l'API valide, pour rendre « referent_phone »
/// présentable à un utilisateur. Un champ absent du catalogue est simplement
/// désouligné (`referent_phone` → « referent phone »).
const Map<String, String> kFieldLabels = {
  'identifiant': 'L’identifiant',
  'code': 'Le code',
  'email': 'L’adresse email',
  'phone': 'Le numéro de téléphone',
  'name': 'Le nom',
  'first_name': 'Le prénom',
  'last_name': 'Le nom',
  'password': 'Le mot de passe',
  'mot_de_passe': 'Le mot de passe',
  'mot_de_passe_actuel': 'Le mot de passe actuel',
  'nouveau_mot_de_passe': 'Le nouveau mot de passe',
  'referent_phone': 'Le téléphone du référent',
  'referent_email': 'L’email du référent',
  'referent_first_name': 'Le prénom du référent',
  'referent_last_name': 'Le nom du référent',
  'address': 'L’adresse',
  'siret': 'Le numéro SIRET',
  'logo': 'Le logo',
  'signature': 'La signature',
  'photo': 'La photo',
  'date': 'La date',
  'start_date': 'La date de début',
  'end_date': 'La date de fin',
  'role': 'Le rôle',
  'period': 'La période',
  'url': 'L’adresse web',
};

/// Traduit les messages de validation de Laravel (toujours en anglais, la
/// locale de l'API est `en`) en formulation française neutre. Un message déjà
/// français — certains sont personnalisés côté serveur — ne correspond à
/// aucun motif et ressort tel quel.
String _translateValidationMessage(String raw) {
  final msg = raw.trim();
  final patterns = <RegExp, String Function(Match)>{
    RegExp(r'has already been taken', caseSensitive: false): (_) =>
        'cette valeur est déjà utilisée',
    RegExp(r'field is required', caseSensitive: false): (_) =>
        'ce champ est obligatoire',
    RegExp(r'must be at least (\d+) characters', caseSensitive: false): (m) =>
        'doit contenir au moins ${m[1]} caractères',
    RegExp(r'may not be greater than (\d+) characters', caseSensitive: false):
        (m) => 'ne doit pas dépasser ${m[1]} caractères',
    RegExp(r'must be between (\d+) and (\d+) characters',
            caseSensitive: false): (m) =>
        'doit contenir entre ${m[1]} et ${m[2]} caractères',
    RegExp(r'must be a valid email', caseSensitive: false): (_) =>
        'doit être une adresse email valide',
    RegExp(r'must be a valid date', caseSensitive: false): (_) =>
        'doit être une date valide',
    RegExp(r'must be a valid URL', caseSensitive: false): (_) =>
        'doit être une adresse web valide',
    RegExp(r'field format is invalid|format is invalid',
            caseSensitive: false): (_) =>
        'n’a pas le bon format',
    RegExp(r'must be a number|must be an integer|must be a numeric',
            caseSensitive: false): (_) =>
        'doit être un nombre',
    RegExp(r'must be a string', caseSensitive: false): (_) =>
        'doit être un texte',
    RegExp(r'must be an image', caseSensitive: false): (_) =>
        'doit être une image',
    RegExp(r'confirmation does not match', caseSensitive: false): (_) =>
        'ne correspond pas à la confirmation',
    RegExp(r'may not be greater than ([\d.,]+)', caseSensitive: false): (m) =>
        'ne doit pas dépasser ${m[1]}',
    RegExp(r'must be at least ([\d.,]+)', caseSensitive: false): (m) =>
        'doit être au moins ${m[1]}',
    RegExp(r'is prohibited', caseSensitive: false): (_) =>
        'ne doit pas être renseigné',
  };
  for (final entry in patterns.entries) {
    final match = entry.key.firstMatch(msg);
    if (match != null) return entry.value(match);
  }
  return msg;
}

/// Construit un message utilisateur à partir du `details` d'une
/// `VALIDATION_FAILED` (`{ champ: [messages] }`). Renvoie `null` si le détail
/// ne contient rien d'exploitable — l'appelant retombe alors sur le catalogue.
///
/// Limité à 3 champs, un message par champ : au-delà, l'écran de saisie est
/// plus utile qu'un pavé de texte.
String? validationErrorMessage(Map<String, dynamic> details) {
  final parts = <String>[];
  for (final entry in details.entries) {
    if (parts.length >= 3) {
      parts.add('…');
      break;
    }
    final raw = entry.value;
    final first = raw is List && raw.isNotEmpty ? raw.first : raw;
    if (first is! String || first.trim().isEmpty) continue;
    final label = kFieldLabels[entry.key] ??
        entry.key.replaceAll(RegExp(r'[_.]'), ' ');
    final translated = _translateValidationMessage(first);
    final endsSentence = RegExp(r'[.!?…]$').hasMatch(translated);
    parts.add(endsSentence ? '$label : $translated' : '$label : $translated.');
  }
  return parts.isEmpty ? null : parts.join(' ');
}

/// Message du catalogue pour [code], ou `null` si le code n'est pas couvert.
String? apiErrorMessageForCode(String code) => kApiErrorMessages[code];

/// Message à afficher pour [error], selon la règle de décision documentée
/// en tête de fichier.
String userMessageForError(Object error) {
  if (error is! ApiError) return kNetworkErrorMessage;

  // VALIDATION_FAILED : le message serveur est toujours le même générique,
  // l'information est dans `details` — on le recompose champ par champ.
  if (error.code == 'VALIDATION_FAILED' && error.details != null) {
    final composed = validationErrorMessage(error.details!);
    if (composed != null) return composed;
  }

  final mapped = kApiErrorMessages[error.code];
  if (mapped != null && _alwaysOverride.contains(error.code)) return mapped;

  final serverMessage = error.message.trim();
  if (serverMessage.isNotEmpty) return serverMessage;

  return mapped ?? kGenericErrorMessage;
}

/// Codes qui signent un challenge OTP mort côté serveur : plus aucun code —
/// même le bon — ne le débloquera, un nouvel envoi est obligatoire.
///
/// L'API Laravel actuelle n'émet qu'`INVALID_OTP` (code faux, expiré ou
/// tentatives épuisées ne se distinguent pas sur le fil) : ces deux codes sont
/// conservés au cas où le backend les réintroduirait, mais le blocage «
/// challenge mort » de l'écran de connexion n'est pas déclenchable tant que
/// le serveur ne les renvoie pas.
const Set<String> kOtpNewCodeRequiredCodes = {
  'OTP_TOO_MANY_ATTEMPTS',
  'OTP_EXPIRED',
};

/// `true` si [error] exige la demande d'un nouveau code OTP.
bool requiresNewOtpCode(Object error) =>
    error is ApiError && kOtpNewCodeRequiredCodes.contains(error.code);

/// `true` si [error] est un simple code erroné : l'utilisateur peut réessayer
/// sans redemander de code.
bool isRetryableOtpCode(Object error) =>
    error is ApiError && error.code == 'INVALID_OTP';

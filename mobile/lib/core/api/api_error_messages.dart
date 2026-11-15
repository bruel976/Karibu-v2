// Traduction des codes d'erreur de l'API en messages destinés à l'utilisateur
// final — un employé sur le terrain, pas un intégrateur.
//
// RÈGLE DE DÉCISION (implémentée par `userMessageForError`) :
//
// 1. Erreur qui n'est pas une `ApiError` (réseau coupé, hôte injoignable, JSON
//    illisible) → `kNetworkErrorMessage`. Le `toString()` d'une exception Dart
//    n'est jamais présentable.
// 2. Code présent dans `_alwaysOverride` → le message du catalogue GAGNE contre
//    le serveur. Ces codes-là, et seulement ceux-là, ont un message serveur
//    inexploitable : il fuit un détail d'infrastructure (`OTP_STUB_FORBIDDEN`
//    cite `NODE_ENV` et le fournisseur OTP à configurer) ou il est écrit pour un
//    développeur (`RATE_LIMITED` parle de « requêtes »).
// 3. Sinon, le message du serveur est PRÉFÉRÉ dès qu'il est non vide. Il est
//    déjà en français, contextuel, et souvent plus précis que tout texte figé
//    côté client (« Aucun compte associé à cet email » vs. « à ce numéro »).
//    Le remplacer systématiquement ferait perdre de l'information.
// 4. À défaut de message serveur, repli sur le catalogue, puis sur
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
};

const String kGenericErrorMessage =
    'Une erreur est survenue. Veuillez réessayer.';

const String kNetworkErrorMessage =
    'Connexion impossible. Vérifiez votre connexion internet puis réessayez.';

/// Message du catalogue pour [code], ou `null` si le code n'est pas couvert.
String? apiErrorMessageForCode(String code) => kApiErrorMessages[code];

/// Message à afficher pour [error], selon la règle de décision documentée
/// en tête de fichier.
String userMessageForError(Object error) {
  if (error is! ApiError) return kNetworkErrorMessage;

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

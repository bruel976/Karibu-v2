import 'package:flutter_test/flutter_test.dart';

import 'package:karibu_dagoni/core/api/api_client.dart';
import 'package:karibu_dagoni/core/api/api_error_messages.dart';

/// Messages tels que le backend les renvoie réellement
/// (`api/src/modules/auth/*.ts`), pour éprouver l'arbitrage
/// « message serveur » vs « message du catalogue ».
const _serverMessages = {
  'OTP_TOO_MANY_ATTEMPTS': 'Trop de tentatives sur ce code — demandez un nouveau code',
  'OTP_EXPIRED': 'Code OTP expiré',
  'INVALID_OTP': 'Code OTP invalide',
  'RATE_LIMITED': 'Trop de requêtes — veuillez réessayer plus tard.',
  'OTP_STUB_FORBIDDEN':
      'Le mode OTP « stub » est réservé au développement et aux tests '
          '(NODE_ENV=production). Configurez un fournisseur OTP (twilio ou email) '
          'dans les réglages de la plateforme.',
  'USER_NOT_FOUND': 'Aucun compte associé à cet email',
  'USER_INACTIVE': 'Compte désactivé',
  'EMAIL_NOT_UNIQUE': 'Plusieurs comptes utilisent cet email',
  'INVALID_CREDENTIALS': 'Identifiants invalides',
};

const _coveredCodes = [
  'OTP_TOO_MANY_ATTEMPTS',
  'OTP_EXPIRED',
  'INVALID_OTP',
  'RATE_LIMITED',
  'OTP_STUB_FORBIDDEN',
  'USER_NOT_FOUND',
  'USER_INACTIVE',
  'EMAIL_NOT_UNIQUE',
  'INVALID_CREDENTIALS',
];

void main() {
  group('catalogue des messages', () {
    test('chaque code attendu a un message français exploitable', () {
      for (final code in _coveredCodes) {
        final message = apiErrorMessageForCode(code);
        expect(message, isNotNull, reason: 'code non couvert : $code');
        expect(message!.trim(), isNotEmpty, reason: code);
        // Pas de code d'erreur brut affiché à l'utilisateur.
        expect(message, isNot(contains('_')), reason: code);
        expect(message, isNot(contains(code)), reason: code);
      }
    });

    test('aucun message ne contient de jargon technique', () {
      const banned = ['HTTP', 'NODE_ENV', 'null', 'error', 'exception'];
      for (final entry in kApiErrorMessages.entries) {
        for (final word in banned) {
          expect(
            entry.value.toLowerCase().contains(word.toLowerCase()),
            isFalse,
            reason: '${entry.key} contient « $word »',
          );
        }
      }
    });
  });

  group('userMessageForError', () {
    test('préfère le message du serveur quand il est exploitable', () {
      for (final code in [
        'OTP_TOO_MANY_ATTEMPTS',
        'OTP_EXPIRED',
        'INVALID_OTP',
        'USER_NOT_FOUND',
        'USER_INACTIVE',
        'EMAIL_NOT_UNIQUE',
        'INVALID_CREDENTIALS',
      ]) {
        final server = _serverMessages[code]!;
        expect(
          userMessageForError(ApiError(400, code, server)),
          server,
          reason: code,
        );
      }
    });

    test('OTP_STUB_FORBIDDEN ne laisse fuiter aucun détail d\'infrastructure', () {
      final shown = userMessageForError(
        ApiError(500, 'OTP_STUB_FORBIDDEN', _serverMessages['OTP_STUB_FORBIDDEN']!),
      );
      expect(shown, isNot(contains('NODE_ENV')));
      expect(shown.toLowerCase(), isNot(contains('stub')));
      expect(shown.toLowerCase(), isNot(contains('twilio')));
      expect(shown.toLowerCase(), isNot(contains('production')));
      expect(shown, apiErrorMessageForCode('OTP_STUB_FORBIDDEN'));
      expect(shown, contains('indisponible'));
    });

    test('RATE_LIMITED est reformulé sans vocabulaire technique', () {
      final shown = userMessageForError(
        ApiError(429, 'RATE_LIMITED', _serverMessages['RATE_LIMITED']!),
      );
      expect(shown, apiErrorMessageForCode('RATE_LIMITED'));
      expect(shown.toLowerCase(), isNot(contains('requête')));
    });

    test('replie sur le catalogue quand le serveur ne dit rien', () {
      expect(
        userMessageForError(ApiError(400, 'OTP_EXPIRED', '')),
        apiErrorMessageForCode('OTP_EXPIRED'),
      );
      expect(
        userMessageForError(ApiError(400, 'OTP_EXPIRED', '   ')),
        apiErrorMessageForCode('OTP_EXPIRED'),
      );
    });

    test('code inconnu sans message serveur → message générique', () {
      expect(
        userMessageForError(ApiError(500, 'SOMETHING_ELSE', '')),
        kGenericErrorMessage,
      );
    });

    test('code inconnu avec message serveur → message serveur', () {
      expect(
        userMessageForError(ApiError(409, 'SOMETHING_ELSE', 'Période verrouillée')),
        'Période verrouillée',
      );
    });

    test('erreur non-API (réseau) → message réseau, jamais un toString Dart', () {
      final shown = userMessageForError(Exception('SocketException: refused'));
      expect(shown, kNetworkErrorMessage);
      expect(shown, isNot(contains('SocketException')));
      expect(userMessageForError('boom'), kNetworkErrorMessage);
    });
  });

  group('VALIDATION_FAILED', () {
    ApiError validationError(Map<String, dynamic> details) => ApiError(
          422,
          'VALIDATION_FAILED',
          'Les données envoyées sont invalides.',
          details,
        );

    test('le générique serveur est remplacé par le détail traduit', () {
      final shown = userMessageForError(validationError({
        'referent_phone': ['The referent phone has already been taken.'],
      }));
      expect(shown, 'Le téléphone du référent : cette valeur est déjà utilisée.');
      expect(shown, isNot(contains('invalides')));
      expect(shown, isNot(contains('taken')));
    });

    test('plusieurs champs sont énumérés, bornés à trois puis « … »', () {
      final shown = userMessageForError(validationError({
        'email': ['The email field is required.'],
        'password': ['The password must be at least 12 characters.'],
        'siret': ['The siret field format is invalid.'],
        'name': ['The name field is required.'],
      }));
      expect(shown, contains('L’adresse email : ce champ est obligatoire.'));
      expect(
        shown,
        contains('Le mot de passe : doit contenir au moins 12 caractères.'),
      );
      expect(shown, contains('Le numéro SIRET : n’a pas le bon format.'));
      expect(shown, endsWith('…'));
      expect(shown, isNot(contains('Le nom :')));
    });

    test('un champ hors catalogue est désouligné plutôt que masqué', () {
      final shown = userMessageForError(validationError({
        'payroll_number': ['The payroll number field is required.'],
      }));
      expect(shown, 'payroll number : ce champ est obligatoire.');
    });

    test('un message déjà français du serveur ressort tel quel', () {
      final shown = userMessageForError(validationError({
        'photo': ['La photo est obligatoire pour un pointage.'],
      }));
      expect(shown, 'La photo : La photo est obligatoire pour un pointage.');
    });

    test('sans détails exploitables → repli sur le catalogue', () {
      expect(
        userMessageForError(ApiError(422, 'VALIDATION_FAILED',
            'Les données envoyées sont invalides.')),
        apiErrorMessageForCode('VALIDATION_FAILED'),
      );
      expect(
        userMessageForError(validationError({})),
        apiErrorMessageForCode('VALIDATION_FAILED'),
      );
      expect(
        userMessageForError(validationError({'email': <String>[]})),
        apiErrorMessageForCode('VALIDATION_FAILED'),
      );
    });
  });

  group('classement des erreurs OTP', () {
    test('exigent un nouvel envoi', () {
      expect(requiresNewOtpCode(ApiError(429, 'OTP_TOO_MANY_ATTEMPTS', '')), isTrue);
      expect(requiresNewOtpCode(ApiError(400, 'OTP_EXPIRED', '')), isTrue);
    });

    test('un code simplement erroné reste réessayable', () {
      final wrong = ApiError(400, 'INVALID_OTP', 'Code OTP invalide');
      expect(requiresNewOtpCode(wrong), isFalse);
      expect(isRetryableOtpCode(wrong), isTrue);
    });

    test('ni l\'un ni l\'autre pour les erreurs étrangères au flux OTP', () {
      final other = ApiError(429, 'RATE_LIMITED', '');
      expect(requiresNewOtpCode(other), isFalse);
      expect(isRetryableOtpCode(other), isFalse);
      expect(requiresNewOtpCode(Exception('offline')), isFalse);
      expect(isRetryableOtpCode(Exception('offline')), isFalse);
    });
  });
}

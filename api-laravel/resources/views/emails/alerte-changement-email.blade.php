@component('mail::message')
@component('mail::title')
Demande de changement d'adresse
@endcomponent

Bonjour {{ $firstName }},

Une demande vient d'être faite pour remplacer l'adresse de votre compte Karibu Dagoni par :

@component('mail::panel')
{{ $newEmail }}
@endcomponent

Votre adresse actuelle reste active tant que cette nouvelle adresse n'a pas été confirmée. Aucun code de connexion n'y sera envoyé avant.

Si vous n'êtes pas à l'origine de cette demande, connectez-vous à votre espace pour l'annuler, puis changez votre mot de passe.

Merci de votre vigilance.
@endcomponent

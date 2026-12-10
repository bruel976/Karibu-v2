@component('mail::message')
@component('mail::title')
Votre code de connexion
@endcomponent

Bonjour {{ $firstName }},

Voici le code de connexion à votre espace Karibu Dagoni :

@component('mail::code', ['code' => $code])
@endcomponent

Ce code est valable {{ $validityMinutes }} minutes et ne sert qu'une seule fois.

@component('mail::panel')
Si vous n'êtes pas à l'origine de cette demande, ignorez ce message : personne ne peut se connecter sans ce code, et il expirera de lui-même.
@endcomponent
@endcomponent

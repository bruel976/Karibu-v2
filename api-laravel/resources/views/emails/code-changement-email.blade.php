@component('mail::message')
@component('mail::title')
Confirmez votre nouvelle adresse
@endcomponent

Bonjour {{ $firstName }},

Vous avez demandé à utiliser cette adresse pour votre compte Karibu Dagoni. Voici votre code de confirmation :

@component('mail::code', ['code' => $code])
@endcomponent

Ce code est valable {{ $validityMinutes }} minutes. Tant que vous ne l'aurez pas saisi, votre ancienne adresse reste celle de votre compte.

@component('mail::panel')
Si vous n'êtes pas à l'origine de cette demande, ignorez ce message : sans ce code, rien ne change.
@endcomponent
@endcomponent

<?php

return [

    /*
    |--------------------------------------------------------------------------
    | Signature des jetons d'accès
    |--------------------------------------------------------------------------
    |
    | À défaut de JWT_SECRET, la clé de l'application est utilisée. Elle est
    | générée par artisan key:generate et fait 256 bits, ce qui convient à
    | HS256. Définir JWT_SECRET permet de faire tourner les jetons sans
    | invalider les sessions chiffrées de Laravel.
    |
    */

    'secret' => env('JWT_SECRET', env('APP_KEY')),

    'algo' => 'HS256',

    'issuer' => env('JWT_ISSUER', 'karibu-dagoni'),

    /*
    |--------------------------------------------------------------------------
    | Durées de vie
    |--------------------------------------------------------------------------
    |
    | Le jeton d'accès est court et n'est pas stocké ; le jeton de
    | rafraîchissement est long, stocké haché dans user_refresh_tokens, et
    | remplacé à chaque utilisation.
    |
    */

    'access_ttl_minutes' => (int) env('JWT_ACCESS_TTL', 60),

    'refresh_ttl_jours' => (int) env('JWT_REFRESH_TTL_DAYS', 30),

    /*
    | Une session d'usurpation est volontairement brève : elle sert à constater
    | un problème chez un client, pas à travailler à sa place.
    */
    'impersonation_ttl_minutes' => (int) env('JWT_IMPERSONATION_TTL', 10),

    /*
    |--------------------------------------------------------------------------
    | Codes à usage unique (OTP)
    |--------------------------------------------------------------------------
    |
    | Les codes ne sont pas persistés en base : ils vivent dans le cache, hachés,
    | le temps de leur validité.
    |
    */

    'otp' => [
        'ttl_minutes' => (int) env('OTP_TTL', 5),
        'longueur' => (int) env('OTP_LONGUEUR', 6),
        'tentatives_max' => (int) env('OTP_TENTATIVES_MAX', 5),
    ],

];

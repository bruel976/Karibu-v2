<?php

/*
|--------------------------------------------------------------------------
| Partage des ressources entre origines (CORS)
|--------------------------------------------------------------------------
|
| Sans ce fichier, la valeur par défaut du framework ouvre l'API à toutes les
| origines. Les origines autorisées sont donc déclarées explicitement :
| CORS_ALLOWED_ORIGINS accepte une liste séparée par des virgules, à laquelle
| s'ajoute l'origine du backoffice en développement.
|
| Les origines localhost et 127.0.0.1 sont en outre acceptées sur n'importe
| quel port : Flutter web choisit un port aléatoire à chaque `flutter run`,
| et il serait fastidieux de l'ajouter à la liste à chaque lancement. Le
| motif ne concerne que la machine locale, jamais une origine distante.
|
| L'API est sans état et s'authentifie par un en-tête Authorization : les
| cookies ne sont jamais utilisés, supports_credentials reste donc à false.
|
*/

$origines = array_values(array_filter(array_map(
    'trim',
    explode(',', (string) env('CORS_ALLOWED_ORIGINS', 'http://localhost:8080,http://127.0.0.1:8080')),
)));

return [

    'paths' => ['api/*'],

    'allowed_methods' => ['GET', 'POST', 'PATCH', 'PUT', 'DELETE', 'OPTIONS'],

    'allowed_origins' => $origines,

    'allowed_origins_patterns' => [
        '#^https?://(localhost|127\.0\.0\.1)(:\d+)?$#',
    ],

    'allowed_headers' => ['Accept', 'Authorization', 'Content-Type', 'X-Requested-With'],

    'exposed_headers' => ['Retry-After'],

    'max_age' => 3600,

    'supports_credentials' => false,

];

<?php

return [

    /*
    |--------------------------------------------------------------------------
    | Pilote de hachage
    |--------------------------------------------------------------------------
    */

    'driver' => 'bcrypt',

    /*
    |--------------------------------------------------------------------------
    | Options bcrypt
    |--------------------------------------------------------------------------
    |
    | Le coût est payé à chaque connexion, et aussi à chaque échec : login()
    | hache un mot de passe factice quand le compte est inconnu, pour que la
    | durée de réponse ne trahisse pas son existence. À 12 tours, un hachage
    | prend environ 1,4 s sur une machine de développement, ce qui fait de la
    | route de connexion un levier de déni de service commode malgré sa
    | limitation de débit. 11 tours ramènent ce coût à moins d'une seconde tout
    | en restant nettement au-dessus des recommandations.
    |
    | Les empreintes existantes portent leur propre coût et restent valides :
    | baisser cette valeur ne réinitialise aucun mot de passe.
    |
    */

    'bcrypt' => [
        'rounds' => (int) env('BCRYPT_ROUNDS', 11),
        'verify' => true,
        'limit' => null,
    ],

    'argon' => [
        'memory' => (int) env('ARGON_MEMORY', 65536),
        'threads' => (int) env('ARGON_THREADS', 1),
        'time' => (int) env('ARGON_TIME', 4),
        'verify' => true,
    ],

];

<?php

return [

    /*
    |--------------------------------------------------------------------------
    | Stockage des rapports produits
    |--------------------------------------------------------------------------
    |
    | Le fichier est écrit sur un disque, pas dans la base : la ligne de
    | report_jobs n'en garde que le chemin. Le disque « local » n'est pas
    | exposé publiquement, et c'est voulu — un rapport de pointages porte des
    | signatures et des noms de bénéficiaires, il ne se télécharge qu'à travers
    | une route authentifiée et cloisonnée.
    |
    */

    'disk' => env('REPORTS_DISK', 'local'),

    'path' => 'reports',

    /*
    |--------------------------------------------------------------------------
    | Durée de vie
    |--------------------------------------------------------------------------
    |
    | Passé ce délai, le lien de téléchargement est refusé et le fichier est
    | supprimé par reports:purge. Un rapport se régénère ; le conserver
    | indéfiniment ne ferait qu'accumuler des données personnelles sur le
    | disque.
    |
    */

    'ttl_hours' => (int) env('REPORTS_TTL_HOURS', 24),

    /*
    | Amplitude maximale d'un rapport. Sans borne, une plage de dix ans
    | demanderait un document que personne ne lit et une génération que rien
    | n'interrompt.
    */

    'max_days' => (int) env('REPORTS_MAX_DAYS', 366),

    /*
    | Au-delà de ce délai sans avancer, une génération est tenue pour perdue.
    | Le cas normal est couvert par le crochet failed() du job ; ces seuils ne
    | servent qu'aux morts brutales du worker, où aucun code applicatif ne
    | tourne pour signaler l'échec.
    */

    'stale_minutes' => (int) env('REPORTS_STALE_MINUTES', 30),

    /*
    | Durée annoncée au client pour son attente, en secondes. Indicative.
    */

    'estimated_seconds' => 30,

];

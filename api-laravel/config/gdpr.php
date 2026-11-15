<?php

return [

    /*
    |--------------------------------------------------------------------------
    | Stockage des exports RGPD
    |--------------------------------------------------------------------------
    |
    | Un export RGPD est le dossier personnel le plus complet que le système
    | sache produire : identité, pointages, lignes de paie, journal d'actions.
    | Il est écrit sur un disque privé et ne se télécharge que par une route
    | authentifiée, jamais par une URL publique.
    |
    */

    'disk' => env('GDPR_DISK', 'local'),

    'path' => 'gdpr',

    /*
    | Le journal d'actions d'un compte peut compter des dizaines de milliers de
    | lignes. L'export en retient les plus récentes : au-delà, le fichier
    | devient illisible pour la personne qu'il est censé renseigner, et la
    | demande peut être précisée.
    */

    'audit_limit' => (int) env('GDPR_AUDIT_LIMIT', 5000),

];

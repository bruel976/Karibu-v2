<?php

return [

    /*
    |--------------------------------------------------------------------------
    | Limitation de débit
    |--------------------------------------------------------------------------
    |
    | Plafonds appliqués à toutes les routes d'API, en requêtes par minute. Un
    | utilisateur authentifié est compté sur son identifiant plutôt que sur son
    | IP : à Mayotte, tout un tenant peut sortir derrière la même adresse, et un
    | compteur par IP les bloquerait les uns les autres. Les routes
    | d'authentification gardent en plus leur propre plafond, plus strict.
    |
    */

    'debit' => [
        'anonyme' => (int) env('API_RATE_LIMIT_ANONYME', 60),
        'authentifie' => (int) env('API_RATE_LIMIT_AUTHENTIFIE', 120),
    ],

    /*
    |--------------------------------------------------------------------------
    | Taille des champs base64
    |--------------------------------------------------------------------------
    |
    | Signatures, photos et logo sont transmis en base64 et stockés dans des
    | colonnes longText, que MySQL laisse monter jusqu'à 4 Go. Sans plafond
    | applicatif, une seule requête peut y déposer plusieurs mégaoctets, que le
    | mobile retéléchargera ensuite à chaque ouverture de la fiche — sur un
    | réseau où la bande passante n'est pas acquise. Les valeurs sont exprimées
    | en caractères de la chaîne base64, soit environ 4/3 de la taille du
    | fichier d'origine.
    |
    */

    'taille_max' => [
        'signature' => (int) env('API_MAX_SIGNATURE', 200_000),
        'photo' => (int) env('API_MAX_PHOTO', 2_000_000),
        'logo' => (int) env('API_MAX_LOGO', 500_000),
    ],

    /*
    |--------------------------------------------------------------------------
    | Webhooks
    |--------------------------------------------------------------------------
    |
    | L'URL d'un webhook est fournie par le tenant et sera appelée par le
    | serveur : elle ne doit pas pouvoir viser le réseau interne. Le http en
    | clair n'est tolérable qu'en développement, contre un récepteur local.
    |
    */

    /*
    |--------------------------------------------------------------------------
    | Acheminement des codes à usage unique
    |--------------------------------------------------------------------------
    |
    | L'e-mail est le canal principal : il ne dépend pas d'un opérateur mobile,
    | ce qui compte sur un territoire où la couverture n'est pas uniforme. Le
    | SMS reste en repli pour les comptes dont l'adresse n'est pas routable —
    | ceux qui n'en avaient pas au moment de la bascule et ont reçu une adresse
    | en .invalid.
    |
    */

    'otp' => [
        'repli_sms' => (bool) env('OTP_REPLI_SMS', true),
    ],

    /*
    |--------------------------------------------------------------------------
    | Changement d'adresse e-mail
    |--------------------------------------------------------------------------
    |
    | Le code part vers la nouvelle adresse et n'est valable que quelques
    | minutes. Il est distinct de celui de connexion : envoyer un sésame de
    | session à une adresse non encore vérifiée rouvrirait précisément la prise
    | de contrôle que ce cycle referme.
    |
    */

    'changement_email' => [
        'ttl_minutes' => (int) env('EMAIL_CHANGE_TTL', 30),
        'longueur' => (int) env('EMAIL_CHANGE_LONGUEUR', 6),
        'tentatives_max' => (int) env('EMAIL_CHANGE_TENTATIVES_MAX', 5),
    ],

    /*
    |--------------------------------------------------------------------------
    | Politique de mot de passe
    |--------------------------------------------------------------------------
    |
    | La longueur seule, sans exigence de composition : imposer chiffres et
    | majuscules produit surtout des variantes prévisibles du même mot, et se
    | paie cher sur un téléphone, en plein terrain, dans une langue qui n'est
    | pas forcément la première. Le seuil suit en revanche le rayon d'action du
    | rôle — un tenant_admin ouvre tout le dossier social de son tenant, un
    | employé ses seuls pointages.
    |
    | Le maximum est en octets, et vaut 72 : bcrypt ignore silencieusement tout
    | ce qui dépasse, un plafond annoncé plus haut serait mensonger.
    |
    | La vérification des fuites connues interroge Have I Been Pwned en
    | k-anonymat — seuls cinq caractères d'empreinte SHA-1 quittent le serveur.
    | Elle laisse passer si le service est injoignable, et n'est demandée qu'aux
    | rôles d'administration.
    |
    */

    'mot_de_passe' => [
        'longueur_min' => [
            'super_admin' => (int) env('PASSWORD_MIN_ADMIN', 12),
            'tenant_admin' => (int) env('PASSWORD_MIN_ADMIN', 12),
            'employee' => (int) env('PASSWORD_MIN_EMPLOYE', 10),
        ],

        'octets_max' => 72,

        'verifier_compromission' => (bool) env('PASSWORD_VERIFIER_COMPROMISSION', true),
    ],

    'webhooks' => [
        'allow_http' => (bool) env('WEBHOOKS_ALLOW_HTTP', false),
    ],

];

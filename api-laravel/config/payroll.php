<?php

return [

    /*
    |--------------------------------------------------------------------------
    | Rubriques canoniques
    |--------------------------------------------------------------------------
    |
    | Codes partagés avec l'API Express : ils constituent le vocabulaire que le
    | tenant fait correspondre aux codes de son logiciel de paie, et sont donc
    | gardés tels quels — les renommer casserait les mappings existants.
    |
    */

    'codes' => [
        'normal' => 'H_NORM',
        'night' => 'H_NUIT',
        'sunday' => 'H_DIM',
        'holiday' => 'H_FERIE',
        'complementary' => 'H_COMP',
        'overtime' => 'H_SUP',
        'travel' => 'H_DEPLAC',
        'mileage' => 'IK',
        'standby' => 'H_ASTREINTE',
        'leave' => 'ABS_CP',
        'sick_leave' => 'ABS_MALADIE',
        'unpaid_leave' => 'ABS_SANS_SOLDE',
    ],

    /*
    |--------------------------------------------------------------------------
    | Garde-fous de la ventilation
    |--------------------------------------------------------------------------
    |
    | Une vacation plus longue que ce plafond est écartée et signalée : c'est
    | presque toujours une inversion de saisie entre arrivée et départ.
    |
    */

    'max_vacation_minutes' => (int) env('PAYROLL_MAX_VACATION_MINUTES', 16 * 60),

    'max_travel_gap_minutes' => (int) env('PAYROLL_MAX_TRAVEL_GAP', 60),

    /** Jours chargés de part et d'autre du mois, pour les vacations à cheval. */
    'loading_margin_days' => 7,

    /*
    |--------------------------------------------------------------------------
    | Modèles de profils d'export
    |--------------------------------------------------------------------------
    |
    | Points de départ proposés à un tenant qui configure son export de paie,
    | un par logiciel cible. Ce sont des gabarits en lecture seule : le tenant en
    | crée un profil qu'il ajuste ensuite, les largeurs et les codes dépendant du
    | paramétrage de son dossier.
    |
    | Repris du catalogue de l'API Express (src/config/payroll.ts) pour que les
    | deux piles proposent les mêmes modèles.
    |
    */

    'export_templates' => [
        [
            'id' => 'generic_csv',
            'name' => 'CSV générique',
            'description' => 'Fichier CSV avec en-tête, séparateur point-virgule. À utiliser quand le logiciel cible accepte un import libre.',
            'format' => 'csv',
            'target_software' => 'generic',
            'encoding' => 'utf-8',
            'separator' => ';',
            'decimal_separator' => ',',
            'decimal_places' => 2,
            'include_header' => true,
            'columns' => [
                ['field' => 'payroll_number', 'header' => 'Matricule'],
                ['field' => 'target_code', 'header' => 'Code'],
                ['field' => 'quantity', 'header' => 'Quantité'],
                ['field' => 'period', 'header' => 'Période'],
            ],
        ],
        [
            'id' => 'sage100',
            'name' => 'Sage 100 (Paie & RH)',
            'description' => 'Fichier à largeur fixe sans en-tête. Largeurs et codes paie à caler sur le paramétrage du dossier Sage.',
            'format' => 'fixed_width',
            'target_software' => 'sage100',
            'encoding' => 'iso-8859-1',
            'separator' => ';',
            'decimal_separator' => ',',
            'decimal_places' => 2,
            // Sage n'attend généralement pas de ligne d'en-tête dans le fichier importé.
            'include_header' => false,
            'columns' => [
                ['field' => 'payroll_number', 'header' => 'Matricule', 'width' => 10, 'align' => 'left', 'padding' => ' '],
                ['field' => 'target_code', 'header' => 'Code', 'width' => 8, 'align' => 'left', 'padding' => ' '],
                ['field' => 'quantity', 'header' => 'Quantite', 'width' => 10, 'align' => 'right', 'padding' => ' '],
            ],
        ],
        [
            'id' => 'silae',
            'name' => 'Silae (éléments variables de paie)',
            'description' => 'Classeur XLSX avec en-tête. Les codes cibles se règlent par les mappings de rubriques.',
            'format' => 'xlsx',
            'target_software' => 'silae',
            'encoding' => 'utf-8',
            'separator' => ';',
            'decimal_separator' => ',',
            'decimal_places' => 2,
            'include_header' => true,
            'columns' => [
                ['field' => 'payroll_number', 'header' => 'Matricule'],
                ['field' => 'target_code', 'header' => 'Code'],
                ['field' => 'quantity', 'header' => 'Quantité'],
                ['field' => 'period', 'header' => 'Période'],
            ],
        ],
    ],

];

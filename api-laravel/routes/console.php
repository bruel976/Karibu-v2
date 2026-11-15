<?php

use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Schedule;

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

/*
| Entretien des rapports : les fichiers portent des signatures et des noms de
| bénéficiaires, ils ne doivent pas s'accumuler sur le disque au-delà de leur
| durée de vie. La même passe libère les demandes qu'un arrêt brutal du worker
| aurait laissées « en cours ».
|
| Nécessite un scheduler actif : * * * * * php artisan schedule:run
*/
Schedule::command('reports:purge')->hourly();

/*
| Missions restées ouvertes : une journée civile de Mayotte est terminée à 21 h
| UTC. Le balayage tourne juste après, sur la veille locale.
*/
Schedule::command('pointages:scan-anomalies')->dailyAt('21:30');

/*
| Purge RGPD des clients sortis du portefeuille : les comptes, bénéficiaires
| et noms de pointages sont anonymisés deux ans après le soft-delete, les
| pièces comptables étant conservées. L'anonymisation est idempotente, la
| passe mensuelle ne risque rien à repasser sur un tenant déjà purgé.
*/
Schedule::command('tenants:anonymize-trashed', ['--days' => 730])->monthlyOn(1, '03:00');

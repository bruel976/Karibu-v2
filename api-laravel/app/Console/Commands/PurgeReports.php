<?php

namespace App\Console\Commands;

use App\Services\Reports\ReportJobService;
use Illuminate\Console\Command;

/**
 * Entretien des rapports : libère les demandes qu'aucun worker ne traite plus
 * et retire du disque les fichiers échus.
 */
class PurgeReports extends Command
{
    protected $signature = 'reports:purge';

    protected $description = 'Échoue les demandes de rapport perdues et supprime les fichiers expirés';

    public function handle(ReportJobService $reports): int
    {
        $result = $reports->purge();

        $this->info("Demandes abandonnées : {$result['failed']} — fichiers supprimés : {$result['purged']}");

        return self::SUCCESS;
    }
}

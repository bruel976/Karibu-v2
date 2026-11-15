<?php

namespace App\Console\Commands;

use App\Services\Pointages\AnomalyScanner;
use Illuminate\Console\Command;
use Illuminate\Support\Carbon;

/**
 * Balayage quotidien des missions restées ouvertes.
 */
class ScanPointageAnomalies extends Command
{
    protected $signature = 'pointages:scan-anomalies {--date= : Journée civile à balayer (défaut : la veille)}';

    protected $description = 'Signale les missions de la veille dont le départ n\'a jamais été pointé';

    public function handle(AnomalyScanner $scanner): int
    {
        $date = $this->option('date');

        if ($date !== null && ! Carbon::hasFormat((string) $date, 'Y-m-d')) {
            $this->error("La date « {$date} » n'est pas au format AAAA-MM-JJ.");

            return self::FAILURE;
        }

        $result = $scanner->scan($date !== null ? (string) $date : null);

        $this->info("Missions examinées : {$result['scanned']} — signalées : {$result['flagged']}");

        return self::SUCCESS;
    }
}

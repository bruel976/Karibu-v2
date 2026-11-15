<?php

namespace App\Services\Pointages;

use App\Models\PointageAnomaly;
use App\Models\PointageSession;
use Illuminate\Database\QueryException;
use Illuminate\Support\Carbon;

/**
 * Balayage des missions dont le départ n'a jamais été pointé.
 *
 * Une mission ouverte n'est pas une anomalie tant que la journée n'est pas
 * finie : l'employé est peut-être encore chez le bénéficiaire. Le balayage
 * porte donc sur la veille, au sens du jour civil de Mayotte — c'est ainsi que
 * pointage_sessions.date est écrit, et raisonner en UTC ferait examiner le
 * mauvais jour pendant les trois premières heures de la journée locale.
 */
class AnomalyScanner
{
    /**
     * @return array{scanned: int, flagged: int}
     */
    public function scan(?string $date = null): array
    {
        $day = $date !== null
            ? Carbon::parse($date)->toDateString()
            : now()->setTimezone(PointageService::TIMEZONE)->subDay()->toDateString();

        $open = PointageSession::query()
            ->allTenants()
            ->whereDate('date', $day)
            ->whereNull('departure_time')
            ->select(['id', 'tenant_id', 'status']);

        $scanned = 0;
        $flagged = 0;

        // Par lots : le balayage couvre tous les tenants, et sa mémoire ne doit
        // pas dépendre du nombre de missions ouvertes de la journée.
        $open->chunkById(500, function ($chunk) use (&$scanned, &$flagged): void {
            foreach ($chunk as $pointage) {
                $scanned++;

                // Le balayage est rejouable — relance manuelle, seconde instance,
                // ordonnanceur qui double un tour — donc l'anomalie n'est posée
                // qu'une fois, et le compteur ne retient que les nouvelles.
                if ($this->flagMissingDeparture((string) $pointage->getKey())) {
                    $flagged++;
                }

                if ($pointage->status !== 'anomaly') {
                    $pointage->update(['status' => 'anomaly']);
                }
            }
        });

        return ['scanned' => $scanned, 'flagged' => $flagged];
    }

    /**
     * Pose l'anomalie « départ non pointé » une seule fois par mission.
     *
     * L'index unique (pointage, type) rend inoffensive la course entre deux
     * tours simultanés : la contrainte d'unicité lève l'exception, la ligne
     * existe déjà, et ce tour ne la compte pas comme nouvelle.
     */
    private function flagMissingDeparture(string $pointageId): bool
    {
        try {
            $anomaly = PointageAnomaly::query()->firstOrCreate(
                [
                    'pointage_session_id' => $pointageId,
                    'type' => AnomalyDetector::MISSING_DEPARTURE,
                ],
                ['message' => 'Aucun départ pointé pour cette journée.', 'source' => PointageAnomaly::SOURCE_SCANNER],
            );

            return $anomaly->wasRecentlyCreated;
        } catch (QueryException $exception) {
            if (($exception->errorInfo[1] ?? null) === 1062) {
                return false;
            }

            throw $exception;
        }
    }
}

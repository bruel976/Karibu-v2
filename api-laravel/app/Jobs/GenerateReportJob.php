<?php

namespace App\Jobs;

use App\Models\ReportJob;
use App\Services\Reports\ReportJobService;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;
use Illuminate\Support\Facades\Log;
use Throwable;

/**
 * Génération d'un rapport hors de la requête.
 *
 * Une seule tentative, volontairement. Le suspect le plus probable d'un échec
 * est le rendu lui-même — une plage large, des centaines de signatures, la
 * mémoire — et rejouer ce rendu à l'identique reproduirait le plantage en
 * boucle. Un échec porteur d'un message rend la main au client, à qui il
 * appartient de relancer une demande, éventuellement plus courte.
 */
class GenerateReportJob implements ShouldQueue
{
    use Queueable;

    public int $tries = 1;

    /** Une génération plus longue que cela n'aboutira pas. */
    public int $timeout = 600;

    public function __construct(public readonly string $reportJobId) {}

    public function handle(ReportJobService $reports): void
    {
        $reports->run($this->reportJobId);
    }

    /**
     * Dernier recours : si handle() n'a pas pu marquer l'échec lui-même — file
     * saturée, délai dépassé, mémoire épuisée — la ligne ne doit pas rester en
     * « en cours » à faire attendre le client indéfiniment.
     */
    public function failed(?Throwable $exception): void
    {
        $job = ReportJob::query()->allTenants()->find($this->reportJobId);

        if ($job === null || $job->status === ReportJob::STATUS_DONE) {
            return;
        }

        Log::warning('Demande de rapport abandonnée', [
            'job_id' => $this->reportJobId,
            'exception' => $exception?->getMessage(),
        ]);

        $job->update([
            'status' => ReportJob::STATUS_FAILED,
            'error' => $job->error ?? 'La génération a échoué. Relancez la demande.',
            'finished_at' => now(),
        ]);
    }
}

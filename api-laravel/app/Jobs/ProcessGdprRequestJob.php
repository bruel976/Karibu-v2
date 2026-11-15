<?php

namespace App\Jobs;

use App\Models\GdprRequest;
use App\Services\Platform\GdprExecutor;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;
use Illuminate\Support\Facades\Log;
use Throwable;

/**
 * Exécution d'une demande RGPD hors de la requête.
 *
 * Une seule tentative : une anonymisation à demi appliquée puis rejouée
 * risquerait de retomber sur les contraintes d'unicité qu'elle vient d'écrire.
 * L'anonymisation est d'ailleurs faite en transaction, donc elle a lieu
 * entièrement ou pas du tout, et une demande restée « en cours » se voit et se
 * relance à la main.
 */
class ProcessGdprRequestJob implements ShouldQueue
{
    use Queueable;

    public int $tries = 1;

    public int $timeout = 300;

    public function __construct(public readonly string $requestId) {}

    public function handle(GdprExecutor $executor): void
    {
        $executor->process($this->requestId);
    }

    public function failed(?Throwable $exception): void
    {
        Log::error('Demande RGPD en échec', [
            'request_id' => $this->requestId,
            'exception' => $exception?->getMessage(),
        ]);

        GdprRequest::query()
            ->whereKey($this->requestId)
            ->where('status', '!=', 'processed')
            ->update(['status' => 'rejected', 'processed_at' => now()]);
    }
}

<?php

namespace App\Jobs;

use App\Models\WebhookDelivery;
use App\Services\Webhooks\WebhookDeliverer;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;
use Throwable;

/**
 * Livraison d'un webhook, reprise comprise.
 *
 * La reprise est portée par la file : quand la tentative échoue de façon
 * reprenable, le job se remet en file avec le délai que le livreur a calculé.
 * Aucun balayage périodique n'est nécessaire, et le délai exact est celui
 * inscrit dans la ligne — les deux ne peuvent pas diverger.
 *
 * tries est haut parce que chaque remise en file compte comme une tentative de
 * la file : c'est le compteur de la livraison, plafonné à MAX_ATTEMPTS, qui
 * décide de l'abandon.
 */
class DeliverWebhookJob implements ShouldQueue
{
    use Queueable;

    public int $tries = 20;

    public int $timeout = 30;

    public function __construct(public readonly string $deliveryId) {}

    public function handle(WebhookDeliverer $deliverer): void
    {
        $delay = $deliverer->attempt($this->deliveryId);

        if ($delay !== null) {
            $this->release($delay);
        }
    }

    /**
     * La file abandonne le job : la ligne ne doit pas rester « en attente »
     * d'une tentative que plus personne ne fera.
     */
    public function failed(?Throwable $exception): void
    {
        $delivery = WebhookDelivery::query()->allTenants()->find($this->deliveryId);

        if ($delivery === null || $delivery->status !== WebhookDelivery::STATUS_PENDING) {
            return;
        }

        $delivery->update([
            'status' => WebhookDelivery::STATUS_FAILED,
            'error' => $exception?->getMessage() ?? 'Livraison abandonnée par la file.',
            'next_attempt_at' => null,
        ]);
    }
}

<?php

namespace App\Services\Webhooks;

use App\Jobs\DeliverWebhookJob;
use App\Models\WebhookDelivery;
use App\Models\WebhookSubscription;
use Illuminate\Support\Facades\Log;
use Throwable;

/**
 * Émission d'un évènement vers les abonnements d'un tenant.
 *
 * Point d'entrée unique appelé par les services métier. L'émission est
 * « au mieux » du point de vue de l'appelant : une erreur d'émission ne doit
 * jamais faire échouer le geste métier qui l'a provoquée. Un pointage
 * enregistré reste enregistré même si le SI du client est injoignable — c'est
 * la livraison qui reprendra, pas le pointage qui sera annulé.
 */
class WebhookDispatcher
{
    public function __construct(private readonly TargetGuard $guard) {}

    /**
     * @param  array<string, mixed>  $data  charge utile ; tenant_id y est ajouté
     * @return int nombre de livraisons mises en file
     */
    public function dispatch(string $event, string $tenantId, array $data = []): int
    {
        try {
            return $this->emit($event, $tenantId, $data);
        } catch (Throwable $exception) {
            Log::error('Émission de webhook en échec', [
                'event' => $event,
                'tenant_id' => $tenantId,
                'exception' => $exception->getMessage(),
            ]);

            return 0;
        }
    }

    /**
     * @param  array<string, mixed>  $data
     */
    private function emit(string $event, string $tenantId, array $data): int
    {
        if (! in_array($event, WebhookContract::EVENTS, true)) {
            // Un évènement inconnu est un défaut chez l'émetteur : on le
            // signale plutôt que de le livrer sous un nom que personne ne
            // pourra souscrire.
            Log::warning('Évènement de webhook inconnu', ['event' => $event]);

            return 0;
        }

        $subscriptions = WebhookSubscription::query()
            ->allTenants()
            ->where('tenant_id', $tenantId)
            ->where('is_active', true)
            ->whereJsonContains('events', $event)
            ->get();

        if ($subscriptions->isEmpty()) {
            return 0;
        }

        $timestamp = now()->toIso8601String();

        // Les octets signés sont figés ici, une fois, et partagés par toutes les
        // livraisons de cet évènement : la signature diffère par le secret, pas
        // par le corps.
        $body = (string) json_encode(
            ['event' => $event, 'timestamp' => $timestamp, 'data' => $data + ['tenant_id' => $tenantId]],
            JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES,
        );

        $queued = 0;

        foreach ($subscriptions as $subscription) {
            $secret = $subscription->secret;

            if (! is_string($secret) || $secret === '') {
                // Sans secret, la livraison ne serait pas vérifiable par le
                // destinataire. L'échec est inscrit au journal pour que le
                // tenant voie qu'il doit faire tourner son secret.
                $this->record($subscription, $event, $body, '', WebhookDelivery::STATUS_FAILED, [
                    'error' => "Aucun secret de signature : faites tourner le secret de cet abonnement avant d'attendre des livraisons.",
                ]);

                continue;
            }

            $delivery = $this->record(
                $subscription,
                $event,
                $body,
                WebhookContract::sign($body, $secret),
                WebhookDelivery::STATUS_PENDING,
                ['next_attempt_at' => now()],
            );

            DeliverWebhookJob::dispatch((string) $delivery->getKey());
            $queued++;
        }

        return $queued;
    }

    /**
     * @param  array<string, mixed>  $extra
     */
    private function record(
        WebhookSubscription $subscription,
        string $event,
        string $body,
        string $signature,
        string $status,
        array $extra = [],
    ): WebhookDelivery {
        /** @var array<string, mixed> $envelope */
        $envelope = json_decode($body, true);

        return WebhookDelivery::create([
            'tenant_id' => $subscription->tenant_id,
            'webhook_subscription_id' => $subscription->getKey(),
            'event' => $event,
            'url' => $subscription->url,
            'payload' => $envelope,
            'body' => $body,
            'signature' => $signature,
            'status' => $status,
            'attempts' => 0,
        ] + $extra);
    }
}

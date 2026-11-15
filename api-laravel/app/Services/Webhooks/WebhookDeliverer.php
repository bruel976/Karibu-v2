<?php

namespace App\Services\Webhooks;

use App\Exceptions\Domain\WebhookTargetRefused;
use App\Models\WebhookDelivery;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;

/**
 * Une tentative de livraison.
 *
 * Renvoie le délai avant la tentative suivante, ou null quand il n'y en aura
 * pas — succès, refus définitif, ou plafond de tentatives atteint. C'est le job
 * de file qui décide quoi en faire ; ce service ne connaît pas la file.
 */
class WebhookDeliverer
{
    /** Délai accordé au destinataire pour répondre. */
    private const TIMEOUT_SECONDS = 10;

    /**
     * Rien de la réponse n'est utilisé en dehors du code HTTP ; on n'en
     * conserve qu'un extrait, pour le journal.
     */
    private const RESPONSE_EXCERPT = 500;

    public function __construct(private readonly TargetGuard $guard) {}

    /**
     * @return int|null délai en secondes avant la tentative suivante
     */
    public function attempt(string $deliveryId): ?int
    {
        $delivery = WebhookDelivery::query()->allTenants()->find($deliveryId);

        if ($delivery === null || $delivery->status !== WebhookDelivery::STATUS_PENDING) {
            return null;
        }

        $attempt = $delivery->attempts + 1;
        $outcome = $this->perform($delivery, $attempt);

        return $this->settle($delivery, $attempt, $outcome);
    }

    /**
     * @return array{kind: string, http: int|null, error: string|null}
     */
    private function perform(WebhookDelivery $delivery, int $attempt): array
    {
        // Le garde-fou est réappliqué juste avant l'appel : l'URL a été
        // contrôlée à l'enregistrement, mais le DNS a pu changer depuis.
        try {
            $this->guard->assertSafe((string) $delivery->url);
        } catch (WebhookTargetRefused $refused) {
            return [
                'kind' => $refused->isTransient() ? 'retryable' : 'permanent',
                'http' => null,
                'error' => $refused->errorCode.' : '.$refused->getMessage(),
            ];
        }

        try {
            $response = Http::withHeaders([
                'Content-Type' => 'application/json',
                'User-Agent' => WebhookContract::USER_AGENT,
                WebhookContract::EVENT_HEADER => (string) $delivery->event,
                WebhookContract::DELIVERY_HEADER => (string) $delivery->getKey(),
                WebhookContract::TIMESTAMP_HEADER => (string) ($delivery->payload['timestamp'] ?? ''),
                WebhookContract::ATTEMPT_HEADER => (string) $attempt,
                WebhookContract::SIGNATURE_HEADER => (string) $delivery->signature,
            ])
                ->timeout(self::TIMEOUT_SECONDS)
                // SSRF : une redirection ne serait pas revalidée, donc jamais
                // suivie. Un 3xx est un échec de livraison.
                ->withoutRedirecting()
                ->withBody((string) $delivery->body, 'application/json')
                ->post((string) $delivery->url);
        } catch (ConnectionException $exception) {
            return ['kind' => 'retryable', 'http' => null, 'error' => 'Échec réseau : '.$exception->getMessage()];
        }

        $status = $response->status();
        $excerpt = mb_substr($response->body(), 0, self::RESPONSE_EXCERPT);

        if ($status >= 200 && $status < 300) {
            return ['kind' => 'success', 'http' => $status, 'error' => null];
        }

        if ($status >= 300 && $status < 400) {
            return [
                'kind' => 'permanent',
                'http' => $status,
                'error' => 'Redirection refusée : les webhooks ne suivent pas les redirections.',
            ];
        }

        // 408, 429 et 5xx : le destinataire peut se rétablir.
        if ($status === 408 || $status === 429 || $status >= 500) {
            return ['kind' => 'retryable', 'http' => $status, 'error' => 'HTTP '.$status.' '.$excerpt];
        }

        // Autres 4xx : le destinataire rejette la requête, réessayer n'y
        // changera rien.
        return ['kind' => 'permanent', 'http' => $status, 'error' => 'HTTP '.$status.' '.$excerpt];
    }

    /**
     * @param  array{kind: string, http: int|null, error: string|null}  $outcome
     */
    private function settle(WebhookDelivery $delivery, int $attempt, array $outcome): ?int
    {
        $common = [
            'attempts' => $attempt,
            'last_attempt_at' => now(),
            'status_http' => $outcome['http'],
            'response' => $outcome['error'],
        ];

        if ($outcome['kind'] === 'success') {
            $delivery->update($common + [
                'status' => WebhookDelivery::STATUS_SUCCESS,
                'error' => null,
                'next_attempt_at' => null,
            ]);

            return null;
        }

        $abandon = $outcome['kind'] === 'permanent' || $attempt >= WebhookContract::MAX_ATTEMPTS;

        if ($abandon) {
            $delivery->update($common + [
                'status' => WebhookDelivery::STATUS_FAILED,
                'error' => $outcome['error'],
                'next_attempt_at' => null,
            ]);

            Log::warning('Livraison de webhook abandonnée', [
                'delivery_id' => $delivery->getKey(),
                'event' => $delivery->event,
                'attempts' => $attempt,
                'reason' => $outcome['error'],
            ]);

            return null;
        }

        $delay = WebhookContract::backoffSeconds($attempt);

        $delivery->update($common + [
            'status' => WebhookDelivery::STATUS_PENDING,
            'error' => $outcome['error'],
            'next_attempt_at' => now()->addSeconds($delay),
        ]);

        return $delay;
    }
}

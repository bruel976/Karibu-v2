<?php

namespace Tests\Feature\Api;

use App\Jobs\DeliverWebhookJob;
use App\Models\Tenant;
use App\Models\WebhookDelivery;
use App\Models\WebhookSubscription;
use App\Services\Webhooks\WebhookContract;
use App\Services\Webhooks\WebhookDeliverer;
use App\Services\Webhooks\WebhookDispatcher;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Queue;

/**
 * Émission et livraison des webhooks : filtrage par évènement souscrit,
 * signature, reprise, et cloisonnement.
 */
class WebhookEmissionTest extends ApiTestCase
{
    /**
     * Cible des tests : une adresse de boucle locale en https, tolérée hors
     * production par le garde-fou SSRF. Un nom de domaine inventé serait refusé
     * avant l'appel — il ne résout pas — et Http::fake() ne serait jamais
     * atteint. Http::fake() intercepte la requête, donc aucun échange TLS n'a
     * lieu.
     */
    private const TARGET = 'https://127.0.0.1:9099/hooks';

    private function subscription(Tenant $tenant, array $events, array $extra = []): WebhookSubscription
    {
        return WebhookSubscription::create(array_merge([
            'tenant_id' => $tenant->getKey(),
            'url' => self::TARGET,
            'secret' => 'secret-de-signature',
            'events' => $events,
            'is_active' => true,
        ], $extra));
    }

    private function dispatcher(): WebhookDispatcher
    {
        return app(WebhookDispatcher::class);
    }

    public function test_seuls_les_abonnements_souscrits_a_l_evenement_recoivent(): void
    {
        Http::fake();

        $tenant = $this->tenant();
        $souscrit = $this->subscription($tenant, ['pointage.arrival', 'period.closed']);
        $autre = $this->subscription($tenant, ['invoice.paid']);

        $queued = $this->dispatcher()->dispatch('pointage.arrival', $tenant->getKey(), ['pointage_id' => 'p1']);

        $this->assertSame(1, $queued);
        $this->assertDatabaseCount('webhook_deliveries', 1);
        $this->assertSame(
            $souscrit->getKey(),
            WebhookDelivery::query()->allTenants()->first()->webhook_subscription_id,
        );
        $this->assertNotSame($autre->getKey(), WebhookDelivery::query()->allTenants()->first()->webhook_subscription_id);
    }

    public function test_un_abonnement_inactif_ne_recoit_pas(): void
    {
        Http::fake();

        $tenant = $this->tenant();
        $this->subscription($tenant, ['pointage.arrival'], ['is_active' => false]);

        $this->assertSame(0, $this->dispatcher()->dispatch('pointage.arrival', $tenant->getKey()));
        $this->assertDatabaseCount('webhook_deliveries', 0);
    }

    public function test_l_abonnement_d_un_autre_tenant_ne_recoit_pas(): void
    {
        Http::fake();

        $mien = $this->tenant('KD-MINE');
        $autre = $this->tenant('KD-OTHER');

        $this->subscription($autre, ['pointage.arrival']);

        $this->assertSame(0, $this->dispatcher()->dispatch('pointage.arrival', $mien->getKey()));
    }

    public function test_un_evenement_inconnu_n_est_pas_emis(): void
    {
        Http::fake();

        $tenant = $this->tenant();
        $this->subscription($tenant, ['pointage.arrival']);

        $this->assertSame(0, $this->dispatcher()->dispatch('pointage.inconnu', $tenant->getKey()));
        $this->assertDatabaseCount('webhook_deliveries', 0);
    }

    public function test_la_livraison_porte_la_signature_du_corps_exact(): void
    {
        Http::fake([self::TARGET => Http::response('', 204)]);

        $tenant = $this->tenant();
        $this->subscription($tenant, ['period.closed']);

        $this->dispatcher()->dispatch('period.closed', $tenant->getKey(), ['period' => '2026-08']);

        $delivery = WebhookDelivery::query()->allTenants()->first();

        $this->assertSame(WebhookDelivery::STATUS_SUCCESS, $delivery->status);
        $this->assertSame(204, $delivery->status_http);
        $this->assertSame(1, $delivery->attempts);
        $this->assertNull($delivery->next_attempt_at);

        Http::assertSent(function ($request) use ($delivery) {
            $body = $request->body();

            // La signature couvre les octets envoyés, pas une re-sérialisation.
            $this->assertSame(
                WebhookContract::sign($body, 'secret-de-signature'),
                $request->header(WebhookContract::SIGNATURE_HEADER)[0],
            );
            $this->assertSame($body, $delivery->body);
            $this->assertSame('period.closed', $request->header(WebhookContract::EVENT_HEADER)[0]);
            $this->assertSame((string) $delivery->getKey(), $request->header(WebhookContract::DELIVERY_HEADER)[0]);
            $this->assertSame('1', $request->header(WebhookContract::ATTEMPT_HEADER)[0]);

            $envelope = json_decode($body, true);
            $this->assertSame('period.closed', $envelope['event']);
            $this->assertSame('2026-08', $envelope['data']['period']);
            // Le tenant est toujours dans la charge utile : le destinataire
            // peut servir plusieurs tenants.
            $this->assertArrayHasKey('tenant_id', $envelope['data']);

            return true;
        });
    }

    public function test_une_erreur_serveur_est_reprise_avec_un_delai_croissant(): void
    {
        Http::fake([self::TARGET => Http::response('en panne', 503)]);
        Queue::fake();

        $tenant = $this->tenant();
        $this->subscription($tenant, ['period.closed']);

        $this->dispatcher()->dispatch('period.closed', $tenant->getKey());

        $delivery = WebhookDelivery::query()->allTenants()->first();

        // Queue::fake() n'exécute pas le job : la livraison reste à faire.
        $this->assertSame(WebhookDelivery::STATUS_PENDING, $delivery->status);
        Queue::assertPushed(DeliverWebhookJob::class);

        // Première tentative, menée à la main : 503 est reprenable.
        $delay = app(WebhookDeliverer::class)->attempt((string) $delivery->getKey());

        $this->assertSame(60, $delay);
        $delivery->refresh();
        $this->assertSame(WebhookDelivery::STATUS_PENDING, $delivery->status);
        $this->assertSame(1, $delivery->attempts);
        $this->assertNotNull($delivery->next_attempt_at);
        $this->assertSame(503, $delivery->status_http);
    }

    public function test_un_refus_definitif_du_destinataire_n_est_pas_repris(): void
    {
        Http::fake([self::TARGET => Http::response('non', 400)]);

        $tenant = $this->tenant();
        $this->subscription($tenant, ['period.closed']);

        $this->dispatcher()->dispatch('period.closed', $tenant->getKey());

        $delivery = WebhookDelivery::query()->allTenants()->first();

        $this->assertSame(WebhookDelivery::STATUS_FAILED, $delivery->status);
        $this->assertSame(400, $delivery->status_http);
        $this->assertNull($delivery->next_attempt_at);
    }

    public function test_une_redirection_n_est_pas_suivie(): void
    {
        Http::fake([self::TARGET => Http::response('', 302, ['Location' => 'http://169.254.169.254/'])]);

        $tenant = $this->tenant();
        $this->subscription($tenant, ['period.closed']);

        $this->dispatcher()->dispatch('period.closed', $tenant->getKey());

        $delivery = WebhookDelivery::query()->allTenants()->first();

        $this->assertSame(WebhookDelivery::STATUS_FAILED, $delivery->status);
        $this->assertStringContainsString('Redirection refusée', (string) $delivery->error);
    }

    public function test_le_plafond_de_tentatives_abandonne_la_livraison(): void
    {
        Http::fake([self::TARGET => Http::response('', 503)]);

        $tenant = $this->tenant();
        $this->subscription($tenant, ['period.closed']);

        $this->dispatcher()->dispatch('period.closed', $tenant->getKey());

        $delivery = WebhookDelivery::query()->allTenants()->first();
        $delivery->update(['attempts' => WebhookContract::MAX_ATTEMPTS - 1]);

        $delay = app(WebhookDeliverer::class)->attempt((string) $delivery->getKey());

        $this->assertNull($delay);
        $this->assertSame(WebhookDelivery::STATUS_FAILED, $delivery->fresh()->status);
    }

    public function test_un_abonnement_sans_secret_echoue_franchement(): void
    {
        Http::fake();

        $tenant = $this->tenant();
        $subscription = $this->subscription($tenant, ['period.closed']);
        $subscription->forceFill(['secret' => null])->save();

        $queued = $this->dispatcher()->dispatch('period.closed', $tenant->getKey());

        $this->assertSame(0, $queued);

        $delivery = WebhookDelivery::query()->allTenants()->first();
        $this->assertSame(WebhookDelivery::STATUS_FAILED, $delivery->status);
        $this->assertStringContainsString('secret', (string) $delivery->error);
        Http::assertNothingSent();
    }

    public function test_un_pointage_emet_l_evenement_correspondant(): void
    {
        Http::fake([self::TARGET => Http::response('', 200)]);

        $tenant = $this->tenant();
        $this->subscription($tenant, ['pointage.arrival', 'pointage.departure']);
        $employee = $this->employee($tenant);

        $pointage = $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', [])
            ->assertCreated()
            ->json('data.id');

        $this->actingAs($employee)
            ->postJson("/api/pointages/{$pointage}/departure", [])
            ->assertOk();

        $events = WebhookDelivery::query()->allTenants()->pluck('event')->all();

        $this->assertContains('pointage.arrival', $events);
        $this->assertContains('pointage.departure', $events);
    }

    public function test_l_echec_d_emission_ne_fait_pas_echouer_le_geste_metier(): void
    {
        // Le destinataire est injoignable : le pointage doit tout de même être
        // enregistré. Un webhook est un effet, pas une condition.
        Http::fake(fn () => throw new ConnectionException('injoignable'));

        $tenant = $this->tenant();
        $this->subscription($tenant, ['pointage.arrival']);
        $employee = $this->employee($tenant);

        $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', [])
            ->assertCreated();

        $this->assertDatabaseCount('pointage_sessions', 1);

        $delivery = WebhookDelivery::query()->allTenants()->first();
        $this->assertSame(WebhookDelivery::STATUS_PENDING, $delivery->status);
        $this->assertStringContainsString('Échec réseau', (string) $delivery->error);
    }
}

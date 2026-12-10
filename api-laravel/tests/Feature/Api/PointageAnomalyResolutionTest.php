<?php

namespace Tests\Feature\Api;

use App\Models\PointageAnomaly;
use App\Models\PointageSession;
use App\Models\Tenant;
use App\Models\User;

/**
 * Traitement des anomalies : résolution, justification, recalcul du statut du
 * pointage, et re-détection rejouée par la correction d'administration
 * (signature, géolocalisation — les horaires, eux, ne se corrigent plus).
 */
class PointageAnomalyResolutionTest extends ApiTestCase
{
    private function strictTenant(array $settings = []): Tenant
    {
        $tenant = $this->tenant();

        $tenant->update(array_merge([
            'signature_required' => true,
            'geolocation_required' => true,
            'standard_start_time' => '08:00:00',
            'late_threshold_minutes' => 15,
        ], $settings));

        return $tenant;
    }

    /**
     * Pointage administré arrivé tard (10 h) et parti à 12 h, sur un tenant qui
     * n'exige ni signature ni géolocalisation : la seule anomalie possible est
     * le retard, ce qui rend les cas déterministes.
     */
    private function latePointage(Tenant $tenant, User $admin): PointageSession
    {
        $employee = $this->employee($tenant);

        $id = $this->actingAs($admin)
            ->postJson('/api/pointages', [
                'employee_id' => $employee->getKey(),
                'date' => now()->setTimezone('Indian/Mayotte')->toDateString(),
                'arrival_time' => '10:00:00',
                'arrival_timestamp' => now()->setTime(10, 0)->toDateTimeString(),
                'departure_time' => '12:00:00',
                'departure_timestamp' => now()->setTime(12, 0)->toDateTimeString(),
            ])
            ->assertCreated()
            ->json('data.id');

        /** @var PointageSession $pointage */
        $pointage = PointageSession::query()->allTenants()->findOrFail($id);

        return $pointage;
    }

    public function test_la_resolution_de_la_derniere_anomalie_ouvre_retablit_le_statut(): void
    {
        $tenant = $this->strictTenant();
        $employee = $this->employee($tenant);
        $admin = $this->tenantAdmin($tenant);

        $id = $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', [])
            ->assertCreated()
            ->json('data.id');

        // Le pointage est signalé par deux anomalies ouvertes.
        $this->assertSame('anomaly', PointageSession::query()->allTenants()->find($id)->status);

        $anomalies = PointageSession::query()->allTenants()->find($id)->anomalies;

        foreach ($anomalies as $index => $anomaly) {
            $response = $this->actingAs($admin)
                ->postJson("/api/pointages/{$id}/anomalies/{$anomaly->getKey()}/resolve", [
                    'action' => 'resolved',
                ])
                ->assertOk();

            $this->assertSame('resolved', $response->json('data.status'));
            $this->assertSame($admin->getKey(), $response->json('data.resolved_by'));
        }

        // Sans départ, la mission traitée redevient « en cours ».
        $this->assertSame('in_progress', PointageSession::query()->allTenants()->find($id)->status);
    }

    public function test_une_justification_exige_une_note(): void
    {
        $tenant = $this->strictTenant();
        $employee = $this->employee($tenant);
        $admin = $this->tenantAdmin($tenant);

        $id = $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', [])
            ->assertCreated()
            ->json('data.id');

        $anomaly = PointageSession::query()->allTenants()->find($id)->anomalies->first();

        $this->actingAs($admin)
            ->postJson("/api/pointages/{$id}/anomalies/{$anomaly->getKey()}/resolve", [
                'action' => 'dismissed',
            ])
            ->assertUnprocessable();

        $this->actingAs($admin)
            ->postJson("/api/pointages/{$id}/anomalies/{$anomaly->getKey()}/resolve", [
                'action' => 'dismissed',
                'note' => 'Visite d\'accompagnement administrative, pas de soin à délivrer.',
            ])
            ->assertOk()
            ->assertJsonPath('data.status', 'dismissed')
            ->assertJsonPath('data.resolution_note', 'Visite d\'accompagnement administrative, pas de soin à délivrer.');
    }

    public function test_l_ajout_manuel_bascule_le_pointage_en_anomalie(): void
    {
        $tenant = $this->strictTenant([
            'signature_required' => false,
            'geolocation_required' => false,
            'late_threshold_minutes' => 1440,
        ]);
        $admin = $this->tenantAdmin($tenant);

        $id = $this->actingAs($admin)
            ->postJson('/api/pointages', [
                'employee_id' => $this->employee($tenant)->getKey(),
                'date' => now()->setTimezone('Indian/Mayotte')->toDateString(),
                'arrival_time' => '08:00:00',
                'arrival_timestamp' => now()->setTime(8, 0)->toDateTimeString(),
            ])
            ->assertCreated()
            ->json('data.id');

        $this->actingAs($admin)
            ->postJson("/api/pointages/{$id}/anomalies", [
                'type' => 'beneficiary_complaint',
                'message' => 'Le bénéficiaire conteste l\'heure de passage annoncée.',
            ])
            ->assertCreated()
            ->assertJsonPath('data.source', 'manual');

        $pointage = PointageSession::query()->allTenants()->find($id);

        $this->assertSame('anomaly', $pointage->status);
    }

    public function test_la_suppression_de_la_derniere_anomalie_ouverte_retablit_le_statut(): void
    {
        // Seuil de retard large : le pointage est horodaté « maintenant » par le
        // serveur, une heure réelle ne doit pas faire naître de retard et
        // rendre le scénario dépendant de l'heure d'exécution.
        $tenant = $this->strictTenant(['late_threshold_minutes' => 1440]);
        $employee = $this->employee($tenant);
        $admin = $this->tenantAdmin($tenant);

        $id = $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', [
                'arrival_employee_signature' => 'data:image/png;base64,AAAA',
                'arrival_gps_accuracy' => 8.5,
            ])
            ->assertCreated()
            ->json('data.id');

        $this->actingAs($employee)
            ->postJson("/api/pointages/{$id}/departure", [
                'departure_employee_signature' => 'data:image/png;base64,BBBB',
                'departure_gps_accuracy' => 8.5,
            ])
            ->assertOk();

        $pointage = PointageSession::query()->allTenants()->find($id);

        // La mission est conforme : aucune anomalie, statut terminé.
        $this->assertSame('completed', $pointage->status);
        $this->assertSame(0, $pointage->anomalies()->count());

        // Une anomalie manuelle, puis sa suppression : le statut revient.
        $anomaly = $this->actingAs($admin)
            ->postJson("/api/pointages/{$id}/anomalies", [
                'type' => 'incident',
                'message' => 'Incident remonté par le bénéficiaire.',
            ])
            ->assertCreated()
            ->json('data.id');

        $this->assertSame('anomaly', $pointage->refresh()->status);

        $this->actingAs($admin)
            ->deleteJson("/api/pointages/{$id}/anomalies/{$anomaly}")
            ->assertNoContent();

        $this->assertSame('completed', $pointage->refresh()->status);
    }

    public function test_les_horaires_d_un_pointage_existant_ne_se_modifient_plus(): void
    {
        $tenant = $this->strictTenant([
            'signature_required' => false,
            'geolocation_required' => false,
        ]);
        $admin = $this->tenantAdmin($tenant);
        $pointage = $this->latePointage($tenant, $admin);
        $arrival = $pointage->arrival_time;

        // Les horaires sont capturés au moment du geste et font foi : toute
        // tentative de correction, même par l'administration, est refusée.
        $patches = [
            ['arrival_time' => '08:00:00'],
            ['departure_time' => '18:00:00'],
            ['arrival_timestamp' => now()->setTime(8, 0)->toDateTimeString()],
            ['departure_timestamp' => now()->setTime(18, 0)->toDateTimeString()],
            ['date' => now()->subDay()->toDateString()],
        ];

        foreach ($patches as $patch) {
            $this->actingAs($admin)
                ->patchJson("/api/pointages/{$pointage->getKey()}", $patch)
                ->assertUnprocessable()
                ->assertJsonPath('error.code', 'VALIDATION_FAILED');
        }

        // Le pointage n'a pas bougé.
        $this->assertSame($arrival, $pointage->refresh()->arrival_time);
    }

    public function test_une_justification_n_est_pas_rouverte_par_la_re_detection(): void
    {
        $tenant = $this->strictTenant([
            'signature_required' => false,
            'geolocation_required' => false,
        ]);
        $admin = $this->tenantAdmin($tenant);
        $pointage = $this->latePointage($tenant, $admin);

        // Une correction sur un champ de détection rejoue celle-ci (les
        // horaires étant figés, la géolocalisation sert de déclencheur) : le
        // retard est constaté, la mission bascule.
        $this->actingAs($admin)
            ->patchJson("/api/pointages/{$pointage->getKey()}", ['arrival_gps_accuracy' => 12.5])
            ->assertOk();

        $late = $pointage->refresh()->anomalies()->where('type', 'late_arrival')->firstOrFail();

        // Le gestionnaire tranche : ce n'est pas un retard qui vaut.
        $this->actingAs($admin)
            ->postJson("/api/pointages/{$pointage->getKey()}/anomalies/{$late->getKey()}/resolve", [
                'action' => 'dismissed',
                'note' => 'Remplaçant envoyé sur un créneau décalé, convenu avec la famille.',
            ])
            ->assertOk();

        // Une re-détection ultérieure, toujours en retard : la justification
        // tient, la mission reste terminée.
        $this->actingAs($admin)
            ->patchJson("/api/pointages/{$pointage->getKey()}", ['arrival_gps_accuracy' => 8])
            ->assertOk();

        $late->refresh();
        $pointage->refresh();

        $this->assertSame('dismissed', $late->status);
        $this->assertSame('completed', $pointage->status);
    }

    public function test_une_anomalie_resolue_rouverte_si_toujours_detectee(): void
    {
        $tenant = $this->strictTenant([
            'signature_required' => false,
            'geolocation_required' => false,
        ]);
        $admin = $this->tenantAdmin($tenant);
        $pointage = $this->latePointage($tenant, $admin);

        $this->actingAs($admin)
            ->patchJson("/api/pointages/{$pointage->getKey()}", ['arrival_gps_accuracy' => 12.5])
            ->assertOk();

        $late = $pointage->refresh()->anomalies()->where('type', 'late_arrival')->firstOrFail();

        // Résolue alors que le retard persiste : la correction d'un autre champ
        // de détection rejoue la détection et la fait renaître.
        $this->actingAs($admin)
            ->postJson("/api/pointages/{$pointage->getKey()}/anomalies/{$late->getKey()}/resolve", [
                'action' => 'resolved',
            ])
            ->assertOk();

        $this->actingAs($admin)
            ->patchJson("/api/pointages/{$pointage->getKey()}", ['arrival_gps_accuracy' => 8])
            ->assertOk();

        $late->refresh();

        $this->assertSame('open', $late->status);
        $this->assertSame('anomaly', $pointage->refresh()->status);
    }

    public function test_le_kpi_dashboard_ne_compte_que_les_anomalies_ouvertes(): void
    {
        $tenant = $this->strictTenant();
        $employee = $this->employee($tenant);
        $admin = $this->tenantAdmin($tenant);

        $id = $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', [])
            ->assertCreated()
            ->json('data.id');

        $this->actingAs($admin)
            ->getJson('/api/tenant/dashboard')
            ->assertOk()
            ->assertJsonPath('data.anomalies', 1);

        foreach (PointageSession::query()->allTenants()->find($id)->anomalies as $anomaly) {
            $this->actingAs($admin)
                ->postJson("/api/pointages/{$id}/anomalies/{$anomaly->getKey()}/resolve", [
                    'action' => 'resolved',
                ])
                ->assertOk();
        }

        $this->actingAs($admin)
            ->getJson('/api/tenant/dashboard')
            ->assertOk()
            ->assertJsonPath('data.anomalies', 0);
    }
}

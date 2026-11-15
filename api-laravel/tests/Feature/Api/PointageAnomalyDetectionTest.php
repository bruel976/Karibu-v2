<?php

namespace Tests\Feature\Api;

use App\Models\PointageSession;
use App\Models\Tenant;
use App\Services\Pointages\AnomalyDetector;

/**
 * Détection branchée sur les données : réglages du tenant appliqués, anomalies
 * inscrites, statut basculé, et balayage des missions restées ouvertes.
 */
class PointageAnomalyDetectionTest extends ApiTestCase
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

    public function test_un_pointage_sans_signature_ni_gps_est_signale(): void
    {
        $tenant = $this->strictTenant();
        $employee = $this->employee($tenant);

        $id = $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', [])
            ->assertCreated()
            ->json('data.id');

        $pointage = PointageSession::query()->allTenants()->find($id);

        $this->assertSame('anomaly', $pointage->status);

        $types = $pointage->anomalies()->pluck('type')->all();

        $this->assertContains(AnomalyDetector::MISSING_SIGNATURE, $types);
        $this->assertContains(AnomalyDetector::IMPRECISE_GEOLOCATION, $types);
    }

    public function test_un_tenant_qui_n_exige_rien_ne_voit_pas_d_anomalie(): void
    {
        // Le seuil de retard est neutralisé : sans cela le résultat dépendrait
        // de l'heure à laquelle le test tourne.
        $tenant = $this->strictTenant([
            'signature_required' => false,
            'geolocation_required' => false,
            'late_threshold_minutes' => 1440,
        ]);
        $employee = $this->employee($tenant);

        $id = $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', [])
            ->assertCreated()
            ->json('data.id');

        $pointage = PointageSession::query()->allTenants()->find($id);

        $this->assertSame('in_progress', $pointage->status);
        $this->assertSame(0, $pointage->anomalies()->count());
    }

    public function test_un_pointage_conforme_reste_en_cours(): void
    {
        $tenant = $this->strictTenant(['late_threshold_minutes' => 1440]);
        $employee = $this->employee($tenant);

        $id = $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', [
                'arrival_employee_signature' => 'data:image/png;base64,AAAA',
                'arrival_gps_accuracy' => 8.5,
            ])
            ->assertCreated()
            ->json('data.id');

        $pointage = PointageSession::query()->allTenants()->find($id);

        $this->assertSame('in_progress', $pointage->status);
        $this->assertSame(0, $pointage->anomalies()->count());
    }

    public function test_une_mission_tres_courte_est_signalee_au_depart(): void
    {
        $tenant = $this->strictTenant([
            'signature_required' => false,
            'geolocation_required' => false,
        ]);
        $employee = $this->employee($tenant);

        $id = $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', [])
            ->assertCreated()
            ->json('data.id');

        // Le départ est pointé sur l'heure du serveur : on avance l'arrivée
        // pour obtenir une mission de quelques minutes.
        $pointage = PointageSession::query()->allTenants()->find($id);
        $pointage->forceFill([
            'arrival_time' => now()->setTimezone('Indian/Mayotte')->subMinutes(20)->format('H:i:s'),
            'arrival_timestamp' => now()->subMinutes(20),
        ])->save();

        $this->actingAs($employee)
            ->postJson("/api/pointages/{$id}/departure", [])
            ->assertOk();

        $pointage->refresh();

        $this->assertSame('anomaly', $pointage->status);
        $this->assertContains(
            AnomalyDetector::ABNORMAL_DURATION,
            $pointage->anomalies()->pluck('type')->all(),
        );
    }

    public function test_le_balayage_signale_les_missions_de_la_veille_restees_ouvertes(): void
    {
        $tenant = $this->strictTenant();
        $employee = $this->employee($tenant);

        $veille = now()->setTimezone('Indian/Mayotte')->subDay()->toDateString();

        $ouverte = PointageSession::create([
            'tenant_id' => $tenant->getKey(),
            'employee_id' => $employee->getKey(),
            'employee_name' => 'Anrifia M.',
            'date' => $veille,
            'arrival_time' => '08:00:00',
            'arrival_timestamp' => $veille.' 08:00:00',
            'status' => 'in_progress',
        ]);

        $this->artisan('pointages:scan-anomalies')->assertSuccessful();

        $ouverte->refresh();

        $this->assertSame('anomaly', $ouverte->status);
        $this->assertContains(
            AnomalyDetector::MISSING_DEPARTURE,
            $ouverte->anomalies()->pluck('type')->all(),
        );
    }

    public function test_le_balayage_est_rejouable_sans_dupliquer(): void
    {
        $tenant = $this->strictTenant();
        $employee = $this->employee($tenant);
        $veille = now()->setTimezone('Indian/Mayotte')->subDay()->toDateString();

        $ouverte = PointageSession::create([
            'tenant_id' => $tenant->getKey(),
            'employee_id' => $employee->getKey(),
            'employee_name' => 'Anrifia M.',
            'date' => $veille,
            'arrival_time' => '08:00:00',
            'arrival_timestamp' => $veille.' 08:00:00',
            'status' => 'in_progress',
        ]);

        $this->artisan('pointages:scan-anomalies')->assertSuccessful();
        $this->artisan('pointages:scan-anomalies')->assertSuccessful();

        $this->assertSame(
            1,
            $ouverte->anomalies()->where('type', AnomalyDetector::MISSING_DEPARTURE)->count(),
        );
    }

    public function test_le_balayage_ne_touche_pas_la_journee_en_cours(): void
    {
        $tenant = $this->strictTenant([
            'signature_required' => false,
            'geolocation_required' => false,
            'late_threshold_minutes' => 1440,
        ]);
        $employee = $this->employee($tenant);

        // Une mission ouverte aujourd'hui n'est pas une anomalie : l'employé est
        // peut-être encore chez le bénéficiaire.
        $id = $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', [])
            ->assertCreated()
            ->json('data.id');

        $this->artisan('pointages:scan-anomalies')->assertSuccessful();

        $pointage = PointageSession::query()->allTenants()->find($id);

        $this->assertSame('in_progress', $pointage->status);
        $this->assertSame(0, $pointage->anomalies()->count());
    }

    public function test_la_liste_d_administration_embarque_les_anomalies_detectees(): void
    {
        $tenant = $this->strictTenant();
        $employee = $this->employee($tenant);

        $id = $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', [])
            ->assertCreated()
            ->json('data.id');

        $response = $this->actingAs($this->tenantAdmin($tenant))
            ->getJson('/api/pointages')
            ->assertOk();

        $item = collect($response->json('data'))->firstWhere('id', $id);

        $this->assertNotNull($item);
        $this->assertSame('anomaly', $item['status']);
        $this->assertContains(
            AnomalyDetector::MISSING_SIGNATURE,
            collect($item['anomalies'])->pluck('type')->all(),
        );
        $this->assertContains(
            AnomalyDetector::IMPRECISE_GEOLOCATION,
            collect($item['anomalies'])->pluck('type')->all(),
        );
    }
}

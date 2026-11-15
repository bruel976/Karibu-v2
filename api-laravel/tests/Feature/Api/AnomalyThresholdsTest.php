<?php

namespace Tests\Feature\Api;

use App\Models\PointageSession;
use App\Models\Tenant;
use App\Services\Pointages\AnomalyDetector;

/**
 * Paramétrage fin de la détection : seuil de durée par tenant, heure de début
 * par employé, heure capturée côté téléphone pour les synchros hors-ligne, et
 * garde-fous du balayage planifié.
 */
class AnomalyThresholdsTest extends ApiTestCase
{
    private function relaxedTenant(array $settings = []): Tenant
    {
        $tenant = $this->tenant();

        $tenant->update(array_merge([
            'signature_required' => false,
            'geolocation_required' => false,
            'standard_start_time' => '08:00:00',
            'late_threshold_minutes' => 15,
            'min_duration_minutes' => 60,
        ], $settings));

        return $tenant;
    }

    public function test_le_seuil_de_duree_du_tenant_remplace_le_seuil_par_defaut(): void
    {
        $tenant = $this->relaxedTenant(['min_duration_minutes' => 30]);
        $employee = $this->employee($tenant);
        $admin = $this->tenantAdmin($tenant);

        // Mission de 45 minutes : anormale avec le seuil par défaut (60), tout
        // à fait normale pour un tenant qui n'attend qu'une demi-heure.
        $id = $this->actingAs($admin)
            ->postJson('/api/pointages', [
                'employee_id' => $employee->getKey(),
                'date' => now()->setTimezone('Indian/Mayotte')->toDateString(),
                'arrival_time' => '08:00:00',
                'arrival_timestamp' => now()->setTime(8, 0)->toDateTimeString(),
                'departure_time' => '08:45:00',
                'departure_timestamp' => now()->setTime(8, 45)->toDateTimeString(),
            ])
            ->assertCreated()
            ->json('data.id');

        $this->actingAs($admin)
            ->patchJson("/api/pointages/{$id}", ['arrival_time' => '08:05:00'])
            ->assertOk();

        $pointage = PointageSession::query()->allTenants()->find($id);

        $this->assertSame(0, $pointage->anomalies()->count());
        $this->assertNotSame('anomaly', $pointage->status);
    }

    public function test_le_seuil_de_duree_signale_les_missions_trop_breves(): void
    {
        $tenant = $this->relaxedTenant(['min_duration_minutes' => 30]);
        $employee = $this->employee($tenant);
        $admin = $this->tenantAdmin($tenant);

        $id = $this->actingAs($admin)
            ->postJson('/api/pointages', [
                'employee_id' => $employee->getKey(),
                'date' => now()->setTimezone('Indian/Mayotte')->toDateString(),
                'arrival_time' => '08:00:00',
                'arrival_timestamp' => now()->setTime(8, 0)->toDateTimeString(),
                'departure_time' => '08:20:00',
                'departure_timestamp' => now()->setTime(8, 20)->toDateTimeString(),
            ])
            ->assertCreated()
            ->json('data.id');

        $this->actingAs($admin)
            ->patchJson("/api/pointages/{$id}", ['arrival_time' => '08:05:00'])
            ->assertOk();

        $pointage = PointageSession::query()->allTenants()->find($id);

        $this->assertContains(
            AnomalyDetector::ABNORMAL_DURATION,
            $pointage->anomalies()->pluck('type')->all(),
        );
        $this->assertSame('anomaly', $pointage->status);
    }

    public function test_l_heure_de_debut_de_l_employe_prime_sur_celle_du_tenant(): void
    {
        $tenant = $this->relaxedTenant();
        $employee = $this->employee($tenant);
        $admin = $this->tenantAdmin($tenant);

        // Employé de nuit : 10 h n'est pas un retard quand sa journée commence
        // à 14 h, même si le tenant se lève à 8 h.
        $this->actingAs($admin)
            ->patchJson("/api/tenant/team/{$employee->getKey()}", ['standard_start_time' => '14:00'])
            ->assertOk();

        $id = $this->actingAs($admin)
            ->postJson('/api/pointages', [
                'employee_id' => $employee->getKey(),
                'date' => now()->setTimezone('Indian/Mayotte')->toDateString(),
                'arrival_time' => '10:00:00',
                'arrival_timestamp' => now()->setTime(10, 0)->toDateTimeString(),
            ])
            ->assertCreated()
            ->json('data.id');

        $this->actingAs($admin)
            ->patchJson("/api/pointages/{$id}", ['arrival_time' => '10:05:00'])
            ->assertOk();

        $pointage = PointageSession::query()->allTenants()->find($id);

        $this->assertNotContains(
            AnomalyDetector::LATE_ARRIVAL,
            $pointage->anomalies()->pluck('type')->all(),
        );
    }

    public function test_l_heure_capturee_du_jour_meme_epargne_le_retard_de_synchro(): void
    {
        $tenant = $this->relaxedTenant();
        $employee = $this->employee($tenant);
        $today = now()->setTimezone('Indian/Mayotte')->toDateString();

        $id = $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', [
                'arrival_captured_time' => '07:45:00',
                'arrival_captured_date' => $today,
            ])
            ->assertCreated()
            ->json('data.id');

        $pointage = PointageSession::query()->allTenants()->find($id);

        // L'heure officielle est celle de la réception : si la synchro a
        // traîné, elle est en retard sur le créneau. Sans la prise en compte du
        // capturé du jour même, ce serait un retard factice.
        $this->assertNotContains(
            AnomalyDetector::LATE_ARRIVAL,
            $pointage->anomalies()->pluck('type')->all(),
        );
    }

    public function test_un_capturé_d_un_autre_jour_ne_vaut_pas(): void
    {
        // Début à 0 h pile, seuil 0 : toute heure de réception est en retard,
        // ce qui rend le repli déterministe quelle que soit l'heure du test.
        $tenant = $this->relaxedTenant([
            'standard_start_time' => '00:00:00',
            'late_threshold_minutes' => 0,
        ]);
        $employee = $this->employee($tenant);
        $hier = now()->setTimezone('Indian/Mayotte')->subDay()->toDateString();

        $id = $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', [
                'arrival_captured_time' => '23:59:00',
                'arrival_captured_date' => $hier,
            ])
            ->assertCreated()
            ->json('data.id');

        $pointage = PointageSession::query()->allTenants()->find($id);

        $this->assertContains(
            AnomalyDetector::LATE_ARRIVAL,
            $pointage->anomalies()->pluck('type')->all(),
        );
    }

    public function test_la_correction_officielle_de_l_arrivee_efface_le_capturé(): void
    {
        $tenant = $this->relaxedTenant();
        $employee = $this->employee($tenant);
        $admin = $this->tenantAdmin($tenant);
        $today = now()->setTimezone('Indian/Mayotte')->toDateString();

        $id = $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', [
                'arrival_captured_time' => '07:45:00',
                'arrival_captured_date' => $today,
            ])
            ->assertCreated()
            ->json('data.id');

        $this->actingAs($admin)
            ->patchJson("/api/pointages/{$id}", ['arrival_time' => '10:00:00'])
            ->assertOk();

        $pointage = PointageSession::query()->allTenants()->find($id);

        // L'heure corrigée devient la référence : le capturé est oublié, et le
        // retard officiel est constaté.
        $this->assertNull($pointage->arrival_captured_time);
        $this->assertNull($pointage->arrival_captured_date);
        $this->assertContains(
            AnomalyDetector::LATE_ARRIVAL,
            $pointage->anomalies()->pluck('type')->all(),
        );
    }

    public function test_le_balayage_valide_le_format_de_sa_date(): void
    {
        $this->artisan('pointages:scan-anomalies', ['--date' => 'hier'])->assertFailed();

        $this->artisan('pointages:scan-anomalies', [
            '--date' => now()->setTimezone('Indian/Mayotte')->subDay()->toDateString(),
        ])->assertSuccessful();
    }
}

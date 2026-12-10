<?php

namespace Tests\Feature\Api;

use App\Models\PayrollPeriod;
use App\Models\PointageSession;
use App\Models\Tenant;
use App\Services\Pointages\AnomalyDetector;

/**
 * Règles du backlog : chevauchement de missions, coordonnées incohérentes avec
 * le territoire, et correction d'un pointage après clôture de sa période de paie.
 */
class AnomalyBacklogTest extends ApiTestCase
{
    private function relaxedTenant(array $settings = []): Tenant
    {
        $tenant = $this->tenant();

        $tenant->update(array_merge([
            'signature_required' => false,
            'geolocation_required' => false,
            'standard_start_time' => '08:00:00',
            'late_threshold_minutes' => 1440,
        ], $settings));

        return $tenant;
    }

    public function test_deux_missions_chevauchantes_sont_signalees(): void
    {
        $tenant = $this->relaxedTenant();
        $employee = $this->employee($tenant);
        $admin = $this->tenantAdmin($tenant);

        // Mission administrative couvrant l'instant présent.
        $this->actingAs($admin)
            ->postJson('/api/pointages', [
                'employee_id' => $employee->getKey(),
                'date' => now()->setTimezone('Indian/Mayotte')->toDateString(),
                'arrival_time' => now()->setTimezone('Indian/Mayotte')->subHours(2)->format('H:i:s'),
                'arrival_timestamp' => now()->subHours(2)->toDateTimeString(),
                'departure_time' => now()->setTimezone('Indian/Mayotte')->addHours(2)->format('H:i:s'),
                'departure_timestamp' => now()->addHours(2)->toDateTimeString(),
            ])
            ->assertCreated();

        // L'employé pointe une nouvelle mission pendant que la première court :
        // deux présences simultanées, signalées.
        $id = $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', [])
            ->assertCreated()
            ->json('data.id');

        $pointage = PointageSession::query()->allTenants()->find($id);

        $this->assertContains(
            AnomalyDetector::OVERLAPPING_MISSION,
            $pointage->anomalies()->pluck('type')->all(),
        );
        $this->assertSame('anomaly', $pointage->status);
    }

    public function test_le_chevauchement_persiste_tant_que_les_horaires_se_croisent(): void
    {
        $tenant = $this->relaxedTenant();
        $employee = $this->employee($tenant);
        $admin = $this->tenantAdmin($tenant);
        $today = now()->setTimezone('Indian/Mayotte')->toDateString();

        $this->actingAs($admin)
            ->postJson('/api/pointages', [
                'employee_id' => $employee->getKey(),
                'date' => $today,
                'arrival_time' => now()->setTimezone('Indian/Mayotte')->subHours(2)->format('H:i:s'),
                'arrival_timestamp' => now()->subHours(2)->toDateTimeString(),
                'departure_time' => now()->setTimezone('Indian/Mayotte')->addHours(2)->format('H:i:s'),
                'departure_timestamp' => now()->addHours(2)->toDateTimeString(),
            ])
            ->assertCreated();

        $id = $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', [])
            ->assertCreated()
            ->json('data.id');

        // Les horaires ne se corrigent plus : une re-détection (déclenchée ici
        // par une correction de géolocalisation) constate que le chevauchement
        // existe toujours — le constat reste ouvert, sans doublon.
        $this->actingAs($admin)
            ->patchJson("/api/pointages/{$id}", ['arrival_gps_accuracy' => 12.5])
            ->assertOk();

        $pointage = PointageSession::query()->allTenants()->find($id);
        $overlaps = $pointage->anomalies()->where('type', AnomalyDetector::OVERLAPPING_MISSION);

        $this->assertSame(1, $overlaps->count());
        $this->assertSame('open', $overlaps->first()->status);
        $this->assertSame('anomaly', $pointage->status);
    }

    public function test_des_coordonnees_hors_du_territoire_sont_signalees(): void
    {
        $tenant = $this->relaxedTenant();
        $employee = $this->employee($tenant);

        // Géolocalisation non exigée : la règle d'incohérence vaut dès lors que
        // des coordonnées sont fournies — un (0, 0) ne prouve rien.
        $id = $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', [
                'arrival_lat' => 0,
                'arrival_lng' => 0,
            ])
            ->assertCreated()
            ->json('data.id');

        $pointage = PointageSession::query()->allTenants()->find($id);

        $this->assertContains(
            AnomalyDetector::IMPLAUSIBLE_GEOLOCATION,
            $pointage->anomalies()->pluck('type')->all(),
        );
    }

    public function test_des_coordonnees_de_mayotte_sont_acceptees(): void
    {
        $tenant = $this->relaxedTenant();
        $employee = $this->employee($tenant);

        $id = $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', [
                'arrival_lat' => -12.7805,
                'arrival_lng' => 45.2279,
                'arrival_gps_accuracy' => 12.0,
            ])
            ->assertCreated()
            ->json('data.id');

        $pointage = PointageSession::query()->allTenants()->find($id);

        $this->assertNotContains(
            AnomalyDetector::IMPLAUSIBLE_GEOLOCATION,
            $pointage->anomalies()->pluck('type')->all(),
        );
    }

    public function test_une_correction_apres_cloture_de_periode_est_signalee(): void
    {
        $tenant = $this->relaxedTenant();
        $employee = $this->employee($tenant);
        $admin = $this->tenantAdmin($tenant);
        $today = now()->setTimezone('Indian/Mayotte');

        PayrollPeriod::create([
            'tenant_id' => $tenant->getKey(),
            'period' => $today->format('Y-m'),
            'status' => 'closed',
            'closed_at' => now(),
        ]);

        $id = $this->actingAs($admin)
            ->postJson('/api/pointages', [
                'employee_id' => $employee->getKey(),
                'date' => $today->toDateString(),
                'arrival_time' => '08:00:00',
                'arrival_timestamp' => now()->setTime(8, 0)->toDateTimeString(),
            ])
            ->assertCreated()
            ->json('data.id');

        // Toute correction rejoue la détection, qui constate la période close —
        // ici une correction de géolocalisation, les horaires étant figés.
        $this->actingAs($admin)
            ->patchJson("/api/pointages/{$id}", ['arrival_gps_accuracy' => 12.5])
            ->assertOk();

        $pointage = PointageSession::query()->allTenants()->find($id);

        $this->assertContains(
            AnomalyDetector::CLOSED_PERIOD_MODIFICATION,
            $pointage->anomalies()->pluck('type')->all(),
        );

        // Rejouable sans dupliquer : une seconde correction ne pose qu'un constat.
        $this->actingAs($admin)
            ->patchJson("/api/pointages/{$id}", ['arrival_gps_accuracy' => 8])
            ->assertOk();

        $this->assertSame(
            1,
            $pointage->anomalies()->where('type', AnomalyDetector::CLOSED_PERIOD_MODIFICATION)->count(),
        );
    }

    public function test_une_correction_en_periode_ouverte_ne_pose_pas_de_constat(): void
    {
        $tenant = $this->relaxedTenant();
        $employee = $this->employee($tenant);
        $admin = $this->tenantAdmin($tenant);

        $id = $this->actingAs($admin)
            ->postJson('/api/pointages', [
                'employee_id' => $employee->getKey(),
                'date' => now()->setTimezone('Indian/Mayotte')->toDateString(),
                'arrival_time' => '08:00:00',
                'arrival_timestamp' => now()->setTime(8, 0)->toDateTimeString(),
            ])
            ->assertCreated()
            ->json('data.id');

        $this->actingAs($admin)
            ->patchJson("/api/pointages/{$id}", ['arrival_gps_accuracy' => 12.5])
            ->assertOk();

        $pointage = PointageSession::query()->allTenants()->find($id);

        $this->assertNotContains(
            AnomalyDetector::CLOSED_PERIOD_MODIFICATION,
            $pointage->anomalies()->pluck('type')->all(),
        );
    }
}

<?php

namespace Tests\Feature\Api;

use App\Models\PayrollLine;
use App\Models\PayrollPeriod;
use App\Models\PointageSession;
use App\Models\Tenant;
use App\Models\TenantPayrollFile;
use App\Models\User;

/**
 * Ventilation branchée sur les données : aperçu, génération figée, idempotence
 * et cloisonnement. Les règles de calcul elles-mêmes sont couvertes sans base
 * par AllocationEngineTest.
 */
class PayrollAllocationTest extends ApiTestCase
{
    private function pointage(Tenant $tenant, User $employee, string $date, string $from, string $to): PointageSession
    {
        return PointageSession::create([
            'tenant_id' => $tenant->getKey(),
            'employee_id' => $employee->getKey(),
            'employee_name' => $employee->full_name,
            'date' => $date,
            'arrival_time' => $from,
            'arrival_timestamp' => $date.' '.$from,
            'departure_time' => $to,
            'departure_timestamp' => $date.' '.$to,
            'status' => 'completed',
        ]);
    }

    public function test_l_apercu_ventile_sans_rien_ecrire(): void
    {
        $tenant = $this->tenant();
        $employee = $this->employee($tenant);

        $this->pointage($tenant, $employee, '2026-08-04', '08:00', '16:00');
        $this->pointage($tenant, $employee, '2026-08-05', '20:00', '23:00');

        $data = $this->actingAs($this->tenantAdmin($tenant))
            ->getJson('/api/tenant/payroll/allocation?period=2026-08')
            ->assertOk()
            ->json('data');

        $this->assertSame('2026-08', $data['period']);
        $this->assertSame(['start' => '21:00', 'end' => '06:00'], $data['night_window']);

        $minutes = array_column($data['employees'][0]['elements'], 'minutes', 'code');
        $this->assertSame(540, $minutes['H_NORM']);   // 480 + 60 avant 21:00
        $this->assertSame(120, $minutes['H_NUIT']);   // 21:00 → 23:00

        // Un aperçu n'écrit rien.
        $this->assertDatabaseCount('payroll_lines', 0);
    }

    public function test_la_generation_fige_les_lignes_avec_leurs_champs_denormalises(): void
    {
        $tenant = $this->tenant();
        $employee = $this->employee($tenant);
        $employee->update(['payroll_establishment' => 'Mamoudzou', 'payroll_number' => 'MAT007']);

        TenantPayrollFile::create([
            'tenant_id' => $tenant->getKey(),
            'number' => 'D001',
            'establishments' => ['Mamoudzou', 'Koungou'],
        ]);

        $this->pointage($tenant, $employee, '2026-08-04', '08:00', '16:00');

        $summary = $this->actingAs($this->tenantAdmin($tenant))
            ->postJson('/api/tenant/payroll/lines/generate', ['period' => '2026-08'])
            ->assertOk()
            ->json('data');

        $this->assertSame(1, $summary['employees']);
        $this->assertSame(1, $summary['lines_written']);

        $line = PayrollLine::withoutGlobalScopes()->sole();
        $this->assertSame('H_NORM', $line->canonical_code);
        $this->assertSame(480, $line->quantity_minutes);
        $this->assertSame('HEURE', $line->unit);
        // Le dossier de paie est résolu par l'établissement de l'employé.
        $this->assertSame('D001', $line->payroll_file);
        $this->assertSame('MAT007', $line->payroll_number);
        $this->assertSame('Mamoudzou', $line->establishment);
    }

    public function test_la_generation_est_rejouable_sans_doublon(): void
    {
        $tenant = $this->tenant();
        $employee = $this->employee($tenant);
        $admin = $this->tenantAdmin($tenant);

        $this->pointage($tenant, $employee, '2026-08-04', '08:00', '16:00');

        $this->actingAs($admin)->postJson('/api/tenant/payroll/lines/generate', ['period' => '2026-08'])->assertOk();
        $this->actingAs($admin)->postJson('/api/tenant/payroll/lines/generate', ['period' => '2026-08'])->assertOk();

        $this->assertDatabaseCount('payroll_lines', 1);
        $this->assertSame(480, PayrollLine::withoutGlobalScopes()->sole()->quantity_minutes);
    }

    public function test_une_rubrique_qui_ne_sort_plus_du_calcul_disparait(): void
    {
        $tenant = $this->tenant();
        $employee = $this->employee($tenant);
        $admin = $this->tenantAdmin($tenant);

        $nuit = $this->pointage($tenant, $employee, '2026-08-05', '20:00', '23:00');

        $this->actingAs($admin)->postJson('/api/tenant/payroll/lines/generate', ['period' => '2026-08'])->assertOk();
        $this->assertDatabaseCount('payroll_lines', 2);   // normales + nuit

        // Correction du pointage : la vacation ne mord plus sur la nuit.
        $nuit->update(['departure_time' => '20:30', 'departure_timestamp' => '2026-08-05 20:30']);

        $summary = $this->actingAs($admin)
            ->postJson('/api/tenant/payroll/lines/generate', ['period' => '2026-08'])
            ->assertOk()->json('data');

        $this->assertSame(1, $summary['lines_removed']);
        $this->assertDatabaseCount('payroll_lines', 1);
        $this->assertSame('H_NORM', PayrollLine::withoutGlobalScopes()->sole()->canonical_code);
    }

    public function test_une_periode_fermee_refuse_la_generation(): void
    {
        $tenant = $this->tenant();
        $employee = $this->employee($tenant);
        $this->pointage($tenant, $employee, '2026-08-04', '08:00', '16:00');

        PayrollPeriod::create([
            'tenant_id' => $tenant->getKey(),
            'period' => '2026-08',
            'status' => 'closed',
            'closed_at' => now(),
        ]);

        $this->actingAs($this->tenantAdmin($tenant))
            ->postJson('/api/tenant/payroll/lines/generate', ['period' => '2026-08'])
            ->assertStatus(409)
            ->assertJsonPath('error.code', 'PERIOD_CLOSED');

        $this->assertDatabaseCount('payroll_lines', 0);
    }

    public function test_la_ventilation_ne_voit_que_les_employes_du_tenant(): void
    {
        $tenantA = $this->tenant();
        $tenantB = $this->tenant();

        $chezA = $this->employee($tenantA);
        $chezB = $this->employee($tenantB);

        $this->pointage($tenantA, $chezA, '2026-08-04', '08:00', '16:00');
        $this->pointage($tenantB, $chezB, '2026-08-04', '08:00', '16:00');

        $data = $this->actingAs($this->tenantAdmin($tenantA))
            ->getJson('/api/tenant/payroll/allocation?period=2026-08')
            ->assertOk()->json('data.employees');

        $this->assertCount(1, $data);
        $this->assertSame($chezA->getKey(), $data[0]['employee_id']);

        // Et cibler l'employé d'un autre tenant est introuvable.
        $this->actingAs($this->tenantAdmin($tenantA))
            ->getJson("/api/tenant/payroll/allocation?period=2026-08&employee_id={$chezB->getKey()}")
            ->assertNotFound()
            ->assertJsonPath('error.code', 'EMPLOYEE_NOT_FOUND');
    }

    public function test_un_pointage_aberrant_est_ecarte_et_signale(): void
    {
        $tenant = $this->tenant();
        $employee = $this->employee($tenant);

        // Arrivée et départ identiques : un double-clic, pas une vacation.
        $this->pointage($tenant, $employee, '2026-08-04', '08:00', '08:00');

        $employe = $this->actingAs($this->tenantAdmin($tenant))
            ->getJson('/api/tenant/payroll/allocation?period=2026-08')
            ->assertOk()->json('data.employees.0');

        $this->assertSame([], $employe['elements']);
        $this->assertSame(1, $employe['meta']['ignored_pointages']);
    }

    public function test_un_employe_n_accede_pas_a_la_ventilation(): void
    {
        $tenant = $this->tenant();

        $this->actingAs($this->employee($tenant))
            ->getJson('/api/tenant/payroll/allocation?period=2026-08')
            ->assertForbidden();
    }
}

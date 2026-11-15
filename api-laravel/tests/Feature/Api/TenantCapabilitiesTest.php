<?php

namespace Tests\Feature\Api;

use App\Models\Beneficiary;
use App\Models\PointageSession;
use App\Models\Tenant;
use App\Models\User;

/**
 * Capacités attendues par le backoffice et le mobile, adossées à des colonnes
 * déjà présentes : tableau de bord, logo, clé d'API, désactivation de compte et
 * pointage de départ sans identifiant.
 */
class TenantCapabilitiesTest extends ApiTestCase
{
    public function test_le_tableau_de_bord_ne_compte_que_le_tenant_de_l_acteur(): void
    {
        $tenant = $this->tenant();
        $other = $this->tenant();

        $employee = $this->employee($tenant);
        $this->employee($other);

        Beneficiary::create(['tenant_id' => $tenant->getKey(), 'last_name' => 'Ali', 'first_name' => 'Said']);
        Beneficiary::create(['tenant_id' => $other->getKey(), 'last_name' => 'Autre', 'first_name' => 'Tenant']);

        $this->actingAs($employee)->postJson('/api/pointages/arrival')->assertCreated();

        $data = $this->actingAs($this->tenantAdmin($tenant))
            ->getJson('/api/tenant/dashboard')
            ->assertOk()
            ->json('data');

        $this->assertSame($tenant->getKey(), $data['tenant']['id']);
        $this->assertSame(1, $data['employees']);
        $this->assertSame(1, $data['beneficiaries']);
        $this->assertSame(1, $data['pointages_today']);
        $this->assertSame(1, $data['open_missions']);
    }

    public function test_cycle_du_logo(): void
    {
        $admin = $this->tenantAdmin($this->tenant());

        $this->actingAs($admin)->getJson('/api/tenant/logo')
            ->assertOk()->assertJsonPath('data.logo', null);

        $this->actingAs($admin)->putJson('/api/tenant/logo', ['logo' => 'data:image/png;base64,AAAA'])
            ->assertOk()->assertJsonPath('data.logo', 'data:image/png;base64,AAAA');

        $this->actingAs($admin)->deleteJson('/api/tenant/logo')->assertNoContent();

        $this->actingAs($admin)->getJson('/api/tenant/logo')->assertJsonPath('data.logo', null);
    }

    public function test_la_cle_d_api_n_est_montree_qu_a_sa_generation(): void
    {
        $tenant = $this->tenant();
        $admin = $this->tenantAdmin($tenant);

        $this->actingAs($admin)->getJson('/api/tenant/api-key')
            ->assertOk()->assertJsonPath('data.configured', false);

        $key = $this->actingAs($admin)->postJson('/api/tenant/api-key')
            ->assertCreated()->json('data.api_key');

        $this->assertStringStartsWith('kd_', (string) $key);

        // Seul le hash est conservé, et il ne sort jamais.
        $this->assertSame(hash('sha256', $key), Tenant::find($tenant->getKey())->api_key_hash);

        $shown = $this->actingAs($admin)->getJson('/api/tenant/api-key')->assertOk();
        $shown->assertJsonPath('data.configured', true);
        $this->assertArrayNotHasKey('api_key', $shown->json('data'));
        $this->assertArrayNotHasKey('api_key_hash', $shown->json('data'));

        $this->actingAs($admin)->deleteJson('/api/tenant/api-key')->assertNoContent();
        $this->actingAs($admin)->getJson('/api/tenant/api-key')->assertJsonPath('data.configured', false);
    }

    public function test_retirer_un_compte_le_desactive_sans_perdre_ses_pointages(): void
    {
        $tenant = $this->tenant();
        $employee = $this->employee($tenant);

        PointageSession::create([
            'tenant_id' => $tenant->getKey(),
            'employee_id' => $employee->getKey(),
            'employee_name' => $employee->full_name,
            'date' => '2026-08-04',
            'arrival_time' => '08:00:00',
            'arrival_timestamp' => '2026-08-04 05:00:00',
        ]);

        $this->actingAs($this->tenantAdmin($tenant))
            ->deleteJson("/api/tenant/team/{$employee->getKey()}")
            ->assertOk()
            ->assertJsonPath('data.status', 'inactive');

        // Le compte est toujours là, et son pointage avec lui.
        $this->assertSame('inactive', $employee->refresh()->status);
        $this->assertDatabaseCount('pointage_sessions', 1);

        // La suppression définitive est refusée tant que l'historique existe.
        $this->actingAs($this->tenantAdmin($tenant))
            ->deleteJson("/api/tenant/team/{$employee->getKey()}/hard")
            ->assertStatus(409)
            ->assertJsonPath('error.code', 'RESOURCE_IN_USE');
    }

    public function test_un_compte_sans_historique_se_supprime_definitivement(): void
    {
        $tenant = $this->tenant();
        $employee = $this->employee($tenant);

        $this->actingAs($this->tenantAdmin($tenant))
            ->deleteJson("/api/tenant/team/{$employee->getKey()}/hard")
            ->assertNoContent();

        $this->assertNull(User::find($employee->getKey()));
    }

    public function test_le_depart_se_pointe_sans_connaitre_l_identifiant(): void
    {
        $tenant = $this->tenant();
        $employee = $this->employee($tenant);

        // Ce cas porte sur la résolution de la mission ouverte, pas sur la
        // détection d'anomalies : les réglages qui la déclenchent sont neutralisés.
        $tenant->update([
            'signature_required' => false,
            'geolocation_required' => false,
            'late_threshold_minutes' => 1440,
        ]);

        // Aucune mission ouverte : refus explicite.
        $this->actingAs($employee)->postJson('/api/pointages/departure')
            ->assertStatus(409)
            ->assertJsonPath('error.code', 'NO_OPEN_POINTAGE');

        $this->actingAs($employee)->postJson('/api/pointages/arrival')->assertCreated();

        $closed = $this->actingAs($employee)->postJson('/api/pointages/departure')
            ->assertOk()
            ->json('data');

        $this->assertSame('completed', $closed['status']);
        $this->assertNotNull($closed['departure_timestamp']);

        // Une seconde fois, il n'y a plus rien d'ouvert.
        $this->actingAs($employee)->postJson('/api/pointages/departure')
            ->assertStatus(409)
            ->assertJsonPath('error.code', 'NO_OPEN_POINTAGE');
    }
}

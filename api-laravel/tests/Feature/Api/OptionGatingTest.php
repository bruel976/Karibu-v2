<?php

namespace Tests\Feature\Api;

use Database\Seeders\CatalogueSeeder;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;

/**
 * Contrôle des options : ce que le forfait accorde, ce que le tenant désactive,
 * et la distinction avec les droits.
 */
class OptionGatingTest extends ApiTestCase
{
    public function test_une_option_absente_du_forfait_refuse_la_route(): void
    {
        // Le forfait n'accorde que l'export PDF : les rapports avancés sont
        // hors souscription.
        $tenant = $this->tenant('KD-STARTER', ['pdf_export']);

        $this->actingAs($this->tenantAdmin($tenant))
            ->postJson('/api/tenant/reports', [
                'start_date' => '2026-08-01',
                'end_date' => '2026-08-31',
            ])
            ->assertForbidden()
            ->assertJsonPath('error.code', 'OPTION_NOT_AVAILABLE')
            ->assertJsonPath('error.details.option', 'advanced_reports');
    }

    public function test_une_option_accordee_laisse_passer(): void
    {
        Storage::fake('local');

        $tenant = $this->tenant('KD-PRO', ['pdf_export', 'advanced_reports']);

        $this->actingAs($this->tenantAdmin($tenant))
            ->postJson('/api/tenant/reports', [
                'start_date' => '2026-08-01',
                'end_date' => '2026-08-31',
            ])
            ->assertStatus(202);
    }

    public function test_un_tenant_peut_desactiver_une_option_que_son_forfait_accorde(): void
    {
        $tenant = $this->tenant('KD-PRO', ['pdf_export', 'advanced_reports']);

        DB::table('tenant_disabled_options')->insert([
            'tenant_id' => $tenant->getKey(),
            'option_slug' => 'advanced_reports',
        ]);

        $this->actingAs($this->tenantAdmin($tenant))
            ->postJson('/api/tenant/reports', [
                'start_date' => '2026-08-01',
                'end_date' => '2026-08-31',
            ])
            ->assertForbidden()
            ->assertJsonPath('error.code', 'OPTION_NOT_AVAILABLE');
    }

    public function test_l_export_pdf_garde_sa_propre_option(): void
    {
        // Rapports avancés accordés, export PDF non : le mensuel est refusé,
        // la demande asynchrone passe. Les deux routes ne dépendent pas de la
        // même souscription.
        Storage::fake('local');

        $tenant = $this->tenant('KD-MIXTE', ['advanced_reports']);
        $admin = $this->tenantAdmin($tenant);

        $this->actingAs($admin)
            ->getJson('/api/tenant/reports/monthly?month=2026-08')
            ->assertForbidden()
            ->assertJsonPath('error.details.option', 'pdf_export');

        $this->actingAs($admin)
            ->postJson('/api/tenant/reports', ['start_date' => '2026-08-01', 'end_date' => '2026-08-31'])
            ->assertStatus(202);
    }

    public function test_le_droit_manquant_est_refuse_avant_l_option(): void
    {
        // Un employé n'a pas le droit de générer un rapport : le refus porte sur
        // le rôle, pas sur la souscription — les deux questions sont distinctes
        // et l'ordre des refus doit rester lisible.
        $tenant = $this->tenant('KD-STARTER2', ['pdf_export']);

        $this->actingAs($this->employee($tenant))
            ->postJson('/api/tenant/reports', ['start_date' => '2026-08-01', 'end_date' => '2026-08-31'])
            ->assertForbidden()
            ->assertJsonPath('error.code', 'FORBIDDEN');
    }

    public function test_le_catalogue_livre_les_forfaits_et_leurs_options(): void
    {
        // Le seeder de catalogue doit rendre la plateforme vendable telle
        // quelle : sans forfait accordant une option, toute route protégée
        // refuserait tout le monde.
        $this->seed(CatalogueSeeder::class);

        $this->assertDatabaseHas('plan_options', ['plan_id' => 'starter', 'option_slug' => 'pdf_export']);
        $this->assertDatabaseMissing('plan_options', ['plan_id' => 'starter', 'option_slug' => 'advanced_reports']);
        $this->assertDatabaseHas('plan_options', ['plan_id' => 'enterprise', 'option_slug' => 'api_access']);
        $this->assertDatabaseHas('platform_options', ['slug' => 'advanced_reports', 'is_active' => true]);
    }

    public function test_le_seeder_de_catalogue_est_rejouable(): void
    {
        $this->seed(CatalogueSeeder::class);
        $before = DB::table('plan_options')->count();

        $this->seed(CatalogueSeeder::class);

        $this->assertSame($before, DB::table('plan_options')->count());
    }
}

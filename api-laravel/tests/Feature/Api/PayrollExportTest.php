<?php

namespace Tests\Feature\Api;

use App\Models\ExportProfile;
use App\Models\PayrollItem;
use App\Models\PayrollItemMapping;
use App\Models\PayrollLine;
use App\Models\Tenant;
use App\Models\User;

/**
 * Export branché sur les données : résolution du profil, application des
 * mappings, avertissements agrégés et cloisonnement.
 */
class PayrollExportTest extends ApiTestCase
{
    private function line(Tenant $tenant, User $employee, string $code, int $minutes, array $extra = []): PayrollLine
    {
        return PayrollLine::create([
            'tenant_id' => $tenant->getKey(),
            'employee_id' => $employee->getKey(),
            'period' => '2026-08',
            'canonical_code' => $code,
            'quantity_minutes' => $minutes,
            'unit' => 'HEURE',
            // array_key_exists et non ?? : un null explicite doit rester null.
            'payroll_number' => array_key_exists('payroll_number', $extra) ? $extra['payroll_number'] : 'MAT007',
            'payroll_file' => array_key_exists('payroll_file', $extra) ? $extra['payroll_file'] : 'D001',
            'establishment' => 'Mamoudzou',
        ]);
    }

    private function mapping(Tenant $tenant, string $canonical, string $target, string $software = 'generic'): void
    {
        $item = PayrollItem::create([
            'tenant_id' => $tenant->getKey(),
            'code' => $canonical,
            'label' => $canonical,
            'type' => 'heures',
            'is_active' => true,
        ]);

        PayrollItemMapping::create([
            'tenant_id' => $tenant->getKey(),
            'payroll_item_id' => $item->getKey(),
            'target_software' => $software,
            'target_code' => $target,
        ]);
    }

    public function test_l_export_applique_les_mappings_du_logiciel_cible(): void
    {
        $tenant = $this->tenant();
        $employee = $this->employee($tenant);

        $this->line($tenant, $employee, 'H_NORM', 480);
        $this->mapping($tenant, 'H_NORM', 'HN01');

        $data = $this->actingAs($this->tenantAdmin($tenant))
            ->postJson('/api/tenant/payroll/exports', ['period' => '2026-08'])
            ->assertCreated()
            ->json('data');

        $this->assertSame('export_generic_2026-08.csv', $data['filename']);
        $this->assertSame('text/csv', $data['mime_type']);
        $this->assertSame(1, $data['lines']);
        $this->assertSame([], $data['warnings']);

        $contenu = base64_decode($data['content_base64']);
        $this->assertStringContainsString('MAT007;HN01;8,00', $contenu);
    }

    public function test_sans_ligne_figee_l_export_est_refuse(): void
    {
        $tenant = $this->tenant();

        $this->actingAs($this->tenantAdmin($tenant))
            ->postJson('/api/tenant/payroll/exports', ['period' => '2026-08'])
            ->assertStatus(409)
            ->assertJsonPath('error.code', 'NO_PAYROLL_LINES');
    }

    public function test_les_avertissements_sont_agreges_sans_bloquer_le_fichier(): void
    {
        $tenant = $this->tenant();
        $employee = $this->employee($tenant);

        // Une ligne sans matricule ni dossier, et une rubrique non mappée.
        $this->line($tenant, $employee, 'H_NUIT', 120, ['payroll_number' => null, 'payroll_file' => null]);

        $data = $this->actingAs($this->tenantAdmin($tenant))
            ->postJson('/api/tenant/payroll/exports', ['period' => '2026-08'])
            ->assertCreated()
            ->json('data');

        $this->assertContains('code non mappé: H_NUIT', $data['warnings']);
        $this->assertContains('1 ligne(s) sans matricule', $data['warnings']);
        $this->assertContains('1 ligne(s) sans dossier de paie', $data['warnings']);

        // Le fichier est tout de même produit.
        $this->assertSame(1, $data['lines']);
        $this->assertNotEmpty($data['content_base64']);
    }

    public function test_le_profil_du_tenant_est_appliqué_a_defaut_de_profil_demande(): void
    {
        $tenant = $this->tenant();
        $employee = $this->employee($tenant);
        $this->line($tenant, $employee, 'H_NORM', 480);

        $profile = ExportProfile::create([
            'tenant_id' => $tenant->getKey(),
            'name' => 'Sans en-tête, point décimal',
            'format' => 'csv',
            'encoding' => 'utf-8',
            'separator' => '|',
            'decimal_separator' => '.',
            'decimal_places' => 1,
            'include_header' => false,
            'column_mapping' => [
                ['field' => 'payroll_number', 'header' => 'Mat'],
                ['field' => 'quantity', 'header' => 'Q'],
            ],
        ]);

        Tenant::query()->whereKey($tenant->getKey())
            ->update(['payroll_export_profile_id' => $profile->getKey()]);

        $contenu = base64_decode($this->actingAs($this->tenantAdmin($tenant))
            ->postJson('/api/tenant/payroll/exports', ['period' => '2026-08'])
            ->assertCreated()->json('data.content_base64'));

        $this->assertSame("MAT007|8.0\r\n", $contenu);
    }

    public function test_un_profil_d_un_autre_tenant_est_introuvable(): void
    {
        $tenantA = $this->tenant();
        $tenantB = $this->tenant();
        $this->line($tenantA, $this->employee($tenantA), 'H_NORM', 480);

        $profilB = ExportProfile::create([
            'tenant_id' => $tenantB->getKey(),
            'name' => 'Chez B',
            'format' => 'csv',
            'column_mapping' => [['field' => 'payroll_number', 'header' => 'Mat']],
        ]);

        $this->actingAs($this->tenantAdmin($tenantA))
            ->postJson('/api/tenant/payroll/exports', [
                'period' => '2026-08',
                'profile_id' => $profilB->getKey(),
            ])
            ->assertNotFound()
            ->assertJsonPath('error.code', 'EXPORT_PROFILE_NOT_FOUND');
    }

    public function test_l_export_ne_prend_que_les_lignes_du_tenant(): void
    {
        $tenantA = $this->tenant();
        $tenantB = $this->tenant();

        $this->line($tenantA, $this->employee($tenantA), 'H_NORM', 480);
        $this->line($tenantB, $this->employee($tenantB), 'H_NORM', 480);

        $this->actingAs($this->tenantAdmin($tenantA))
            ->postJson('/api/tenant/payroll/exports', ['period' => '2026-08'])
            ->assertCreated()
            ->assertJsonPath('data.lines', 1);
    }

    public function test_un_employe_n_exporte_pas_la_paie(): void
    {
        $tenant = $this->tenant();

        $this->actingAs($this->employee($tenant))
            ->postJson('/api/tenant/payroll/exports', ['period' => '2026-08'])
            ->assertForbidden();
    }
}

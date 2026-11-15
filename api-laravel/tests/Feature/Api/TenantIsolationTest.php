<?php

namespace Tests\Feature\Api;

use App\Models\Beneficiary;
use App\Models\ExportProfile;
use App\Models\PayrollItem;
use App\Models\PayrollPeriod;
use App\Models\PointageSession;
use Illuminate\Support\Str;

/**
 * Cloisonnement multi-tenant : aucune donnée d'un tenant ne doit fuiter vers un
 * autre, et le super_admin doit pouvoir traverser les frontières.
 */
class TenantIsolationTest extends ApiTestCase
{
    public function test_un_tenant_ne_voit_que_ses_beneficiaires(): void
    {
        $tenantA = $this->tenant();
        $tenantB = $this->tenant();

        $own = Beneficiary::create(['tenant_id' => $tenantA->getKey(), 'last_name' => 'Ali', 'first_name' => 'Said']);
        $other = Beneficiary::create(['tenant_id' => $tenantB->getKey(), 'last_name' => 'Autre', 'first_name' => 'Tenant']);

        $response = $this->actingAs($this->tenantAdmin($tenantA))->getJson('/api/tenant/beneficiaries');

        $response->assertOk()
            ->assertJsonPath('meta.total', 1)
            ->assertJsonPath('data.0.id', $own->getKey());

        // La ressource de l'autre tenant est introuvable, pas seulement interdite.
        $this->actingAs($this->tenantAdmin($tenantA))
            ->getJson("/api/tenant/beneficiaries/{$other->getKey()}")
            ->assertNotFound();
    }

    public function test_un_tenant_ne_peut_pas_modifier_les_donnees_d_un_autre(): void
    {
        $tenantA = $this->tenant();
        $tenantB = $this->tenant();

        $other = Beneficiary::create(['tenant_id' => $tenantB->getKey(), 'last_name' => 'Autre', 'first_name' => 'Tenant']);

        $admin = $this->tenantAdmin($tenantA);

        $this->actingAs($admin)
            ->patchJson("/api/tenant/beneficiaries/{$other->getKey()}", ['last_name' => 'Pirate'])
            ->assertNotFound();

        $this->actingAs($admin)
            ->deleteJson("/api/tenant/beneficiaries/{$other->getKey()}")
            ->assertNotFound();

        $this->assertSame('Autre', $other->refresh()->last_name);
    }

    public function test_tenant_id_est_rempli_automatiquement_a_la_creation(): void
    {
        $tenant = $this->tenant();

        $response = $this->actingAs($this->tenantAdmin($tenant))
            ->postJson('/api/tenant/beneficiaries', ['last_name' => 'Ali', 'first_name' => 'Said']);

        $response->assertCreated()->assertJsonPath('data.tenant_id', $tenant->getKey());
    }

    public function test_un_tenant_ne_peut_pas_forcer_le_tenant_id_d_un_autre(): void
    {
        $tenantA = $this->tenant();
        $tenantB = $this->tenant();

        $response = $this->actingAs($this->tenantAdmin($tenantA))
            ->postJson('/api/tenant/beneficiaries', [
                'last_name' => 'Ali',
                'first_name' => 'Said',
                'tenant_id' => $tenantB->getKey(),
            ]);

        // tenant_id n'est pas dans les règles de validation, il est donc ignoré.
        $response->assertCreated()->assertJsonPath('data.tenant_id', $tenantA->getKey());
    }

    public function test_le_super_admin_voit_tous_les_tenants_et_peut_filtrer(): void
    {
        $tenantA = $this->tenant();
        $tenantB = $this->tenant();

        PayrollItem::create([
            'tenant_id' => $tenantA->getKey(), 'code' => 'HN', 'label' => 'Heures normales', 'type' => 'heures',
        ]);
        PayrollItem::create([
            'tenant_id' => $tenantB->getKey(), 'code' => 'HN', 'label' => 'Heures normales', 'type' => 'heures',
        ]);

        $super = $this->superAdmin();

        $this->actingAs($super)->getJson('/api/tenant/payroll/items')
            ->assertOk()->assertJsonPath('meta.total', 2);

        $this->actingAs($super)->getJson("/api/tenant/payroll/items?tenant_id={$tenantA->getKey()}")
            ->assertOk()->assertJsonPath('meta.total', 1);
    }

    public function test_un_employe_ne_voit_que_ses_propres_pointages(): void
    {
        $tenant = $this->tenant();
        $employee = $this->employee($tenant);
        $colleague = $this->employee($tenant);

        $own = PointageSession::create([
            'tenant_id' => $tenant->getKey(),
            'employee_id' => $employee->getKey(),
            'employee_name' => $employee->full_name,
            'date' => '2026-08-04',
            'arrival_time' => '08:00:00',
            'arrival_timestamp' => '2026-08-04 05:00:00',
        ]);

        $other = PointageSession::create([
            'tenant_id' => $tenant->getKey(),
            'employee_id' => $colleague->getKey(),
            'employee_name' => $colleague->full_name,
            'date' => '2026-08-04',
            'arrival_time' => '08:00:00',
            'arrival_timestamp' => '2026-08-04 05:00:00',
        ]);

        // Le mois est demandé explicitement : sans cela, "mine" filtre sur le
        // mois courant et une date fixe finit par en sortir.
        $this->actingAs($employee)->getJson('/api/pointages/mine?mois=2026-08')
            ->assertOk()
            ->assertJsonPath('meta.total', 1)
            ->assertJsonPath('data.0.id', $own->getKey());

        // La fiche d'un collègue est refusée.
        $this->actingAs($employee)->getJson("/api/pointages/{$other->getKey()}")
            ->assertForbidden()
            ->assertJsonPath('error.code', 'FORBIDDEN');

        // Et la liste complète ne lui est pas ouverte.
        $this->actingAs($employee)->getJson('/api/pointages')->assertForbidden();
    }

    public function test_le_super_admin_doit_designer_le_tenant_pour_ecrire(): void
    {
        $tenant = $this->tenant();
        $super = $this->superAdmin();

        // Sans tenant_id, la ressource n'aurait aucun tenant : refus explicite.
        $this->actingAs($super)
            ->postJson('/api/tenant/beneficiaries', ['last_name' => 'Ali', 'first_name' => 'Said'])
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'TENANT_REQUIRED');

        $this->actingAs($super)
            ->postJson('/api/tenant/beneficiaries', [
                'last_name' => 'Ali',
                'first_name' => 'Said',
                'tenant_id' => (string) Str::uuid(),
            ])
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'TENANT_UNKNOWN');

        $this->actingAs($super)
            ->postJson('/api/tenant/beneficiaries', [
                'last_name' => 'Ali',
                'first_name' => 'Said',
                'tenant_id' => $tenant->getKey(),
            ])
            ->assertCreated()
            ->assertJsonPath('data.tenant_id', $tenant->getKey());
    }

    public function test_le_super_admin_ecrit_dans_le_tenant_qu_il_designe(): void
    {
        $tenantA = $this->tenant();
        $tenantB = $this->tenant();
        $super = $this->superAdmin();
        $employee = $this->employee($tenantA);

        // Le tenant peut aussi être désigné en paramètre de requête, comme en lecture.
        $this->actingAs($super)
            ->postJson("/api/tenant/payroll/items?tenant_id={$tenantB->getKey()}", [
                'code' => 'HN',
                'label' => 'Heures normales',
                'type' => 'heures',
            ])
            ->assertCreated()
            ->assertJsonPath('data.tenant_id', $tenantB->getKey());

        $this->actingAs($super)
            ->postJson('/api/tenant/payroll/periods', [
                'period' => '2026-09',
                'tenant_id' => $tenantA->getKey(),
            ])
            ->assertCreated()
            ->assertJsonPath('data.tenant_id', $tenantA->getKey());

        $this->actingAs($super)
            ->postJson('/api/pointages/arrival', [
                'tenant_id' => $tenantA->getKey(),
                'employee_id' => $employee->getKey(),
            ])
            ->assertCreated()
            ->assertJsonPath('data.tenant_id', $tenantA->getKey())
            ->assertJsonPath('data.employee_id', $employee->getKey());
    }

    public function test_une_ecriture_ne_peut_pas_referencer_l_employe_d_un_autre_tenant(): void
    {
        $tenantA = $this->tenant();
        $tenantB = $this->tenant();
        $super = $this->superAdmin();
        $employeeB = $this->employee($tenantB);

        // L'employé existe, mais pas dans le tenant visé.
        $this->actingAs($super)
            ->postJson('/api/pointages/arrival', [
                'tenant_id' => $tenantA->getKey(),
                'employee_id' => $employeeB->getKey(),
            ])
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'EMPLOYEE_OUTSIDE_TENANT');

        $this->actingAs($this->tenantAdmin($tenantA))
            ->postJson('/api/tenant/payroll/lines', [
                'employee_id' => $employeeB->getKey(),
                'period' => '2026-09',
                'canonical_code' => 'HN',
                'quantity_minutes' => 600,
                'unit' => 'minutes',
            ])
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'EMPLOYEE_OUTSIDE_TENANT');
    }

    public function test_une_periode_fermee_ne_fige_que_les_lignes_de_son_tenant(): void
    {
        $tenantA = $this->tenant();
        $tenantB = $this->tenant();

        // Même libellé de période dans les deux tenants, fermée d'un seul côté.
        PayrollPeriod::create([
            'tenant_id' => $tenantA->getKey(), 'period' => '2026-09',
            'status' => 'closed', 'closed_at' => now(),
        ]);
        PayrollPeriod::create(['tenant_id' => $tenantB->getKey(), 'period' => '2026-09']);

        $line = fn (string $employeeId) => [
            'employee_id' => $employeeId,
            'period' => '2026-09',
            'canonical_code' => 'HN',
            'quantity_minutes' => 600,
            'unit' => 'minutes',
        ];

        $this->actingAs($this->tenantAdmin($tenantA))
            ->postJson('/api/tenant/payroll/lines', $line($this->employee($tenantA)->getKey()))
            ->assertStatus(409)
            ->assertJsonPath('error.code', 'PERIOD_CLOSED');

        $this->actingAs($this->tenantAdmin($tenantB))
            ->postJson('/api/tenant/payroll/lines', $line($this->employee($tenantB)->getKey()))
            ->assertCreated();
    }

    public function test_un_pointage_ne_peut_pas_viser_le_beneficiaire_d_un_autre_tenant(): void
    {
        $tenantA = $this->tenant();
        $tenantB = $this->tenant();
        $employee = $this->employee($tenantA);

        $beneficiaryB = Beneficiary::create([
            'tenant_id' => $tenantB->getKey(), 'last_name' => 'Autre', 'first_name' => 'Tenant',
        ]);

        // Le bénéficiaire existe, la règle exists: passe, mais il relève d'un autre tenant.
        $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', ['beneficiary_id' => $beneficiaryB->getKey()])
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'BENEFICIARY_OUTSIDE_TENANT');

        $own = Beneficiary::create([
            'tenant_id' => $tenantA->getKey(), 'last_name' => 'Ali', 'first_name' => 'Said',
        ]);

        $pointage = $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', ['beneficiary_id' => $own->getKey()])
            ->assertCreated()
            ->json('data');

        // La correction d'un pointage est soumise au même contrôle.
        $this->actingAs($this->tenantAdmin($tenantA))
            ->patchJson("/api/pointages/{$pointage['id']}", ['beneficiary_id' => $beneficiaryB->getKey()])
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'BENEFICIARY_OUTSIDE_TENANT');
    }

    public function test_le_contact_et_le_profil_d_export_d_un_tenant_doivent_lui_appartenir(): void
    {
        $tenantA = $this->tenant();
        $tenantB = $this->tenant();
        $admin = $this->tenantAdmin($tenantA);

        $profileB = ExportProfile::create([
            'tenant_id' => $tenantB->getKey(), 'name' => 'Sage', 'format' => 'csv',
        ]);

        $this->actingAs($admin)
            ->patchJson('/api/tenant/settings', ['contact_user_id' => $this->tenantAdmin($tenantB)->getKey()])
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'CONTACT_OUTSIDE_TENANT');

        $this->actingAs($admin)
            ->patchJson('/api/tenant/settings', ['payroll_export_profile_id' => $profileB->getKey()])
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'EXPORT_PROFILE_OUTSIDE_TENANT');

        $profileA = ExportProfile::create([
            'tenant_id' => $tenantA->getKey(), 'name' => 'Sage', 'format' => 'csv',
        ]);

        $this->actingAs($admin)
            ->patchJson('/api/tenant/settings', [
                'contact_user_id' => $admin->getKey(),
                'payroll_export_profile_id' => $profileA->getKey(),
            ])
            ->assertOk()
            ->assertJsonPath('data.contact_user_id', $admin->getKey())
            ->assertJsonPath('data.payroll_export_profile_id', $profileA->getKey());
    }

    public function test_un_tenant_ne_se_cree_pas_avec_un_contact_deja_designe(): void
    {
        $tenantB = $this->tenant();

        // Le tenant n'existe pas encore : toute référence viserait un autre tenant.
        $this->actingAs($this->superAdmin())
            ->postJson('/api/admin/tenants', [
                'code' => 'KD-NOUVEAU',
                'name' => 'Nouveau tenant',
                'address' => 'Mamoudzou',
                'plan_id' => $this->plan(),
                'expires_on' => '2027-01-01',
                'contact_user_id' => $this->tenantAdmin($tenantB)->getKey(),
            ])
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'PREMATURE_REFERENCE');
    }
}

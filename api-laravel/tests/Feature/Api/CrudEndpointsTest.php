<?php

namespace Tests\Feature\Api;

use App\Models\Beneficiary;
use App\Models\Invoice;
use App\Models\PayrollPeriod;
use App\Models\User;

/**
 * Parcours CRUD des principaux contrôleurs, autorisations de la matrice et
 * traduction des refus de la base.
 */
class CrudEndpointsTest extends ApiTestCase
{
    public function test_les_ressources_publiques_repondent_sans_authentification(): void
    {
        $this->getJson('/api/health')->assertOk()->assertJsonPath('data.status', 'up');

        $this->plan();

        $this->getJson('/api/plans/public')->assertOk()->assertJsonPath('data.0.id', 'essentiel');
    }

    public function test_cycle_complet_sur_un_beneficiaire(): void
    {
        $admin = $this->tenantAdmin($this->tenant());

        $created = $this->actingAs($admin)->postJson('/api/tenant/beneficiaries', [
            'last_name' => 'Ali',
            'first_name' => 'Said',
            'address' => 'Kaweni',
            'phone' => '0639112233',
        ])->assertCreated()->json('data');

        $this->actingAs($admin)->getJson("/api/tenant/beneficiaries/{$created['id']}")
            ->assertOk()->assertJsonPath('data.last_name', 'Ali');

        $this->actingAs($admin)->patchJson("/api/tenant/beneficiaries/{$created['id']}", ['address' => 'Passamainty'])
            ->assertOk()->assertJsonPath('data.address', 'Passamainty');

        $this->actingAs($admin)->deleteJson("/api/tenant/beneficiaries/{$created['id']}")->assertNoContent();

        $this->actingAs($admin)->getJson("/api/tenant/beneficiaries/{$created['id']}")->assertNotFound();
    }

    public function test_la_validation_renvoie_422(): void
    {
        $admin = $this->tenantAdmin($this->tenant());

        $this->actingAs($admin)->postJson('/api/tenant/beneficiaries', ['last_name' => ''])
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'VALIDATION_FAILED')
            ->assertJsonValidationErrors(['last_name', 'first_name'], 'error.details');
    }

    public function test_un_employe_liste_les_beneficiaires_mais_ne_les_modifie_pas(): void
    {
        $tenant = $this->tenant();
        $employee = $this->employee($tenant);

        Beneficiary::create(['tenant_id' => $tenant->getKey(), 'last_name' => 'Ali', 'first_name' => 'Said']);

        $this->actingAs($employee)->getJson('/api/tenant/beneficiaries')->assertOk();

        $this->actingAs($employee)->postJson('/api/tenant/beneficiaries', ['last_name' => 'X', 'first_name' => 'Y'])
            ->assertForbidden()
            ->assertJsonPath('error.code', 'FORBIDDEN');
    }

    public function test_un_employe_depose_la_signature_de_reference(): void
    {
        $tenant = $this->tenant();
        $beneficiary = Beneficiary::create([
            'tenant_id' => $tenant->getKey(), 'last_name' => 'Ali', 'first_name' => 'Said',
        ]);

        $this->actingAs($this->employee($tenant))
            ->putJson("/api/tenant/beneficiaries/{$beneficiary->getKey()}/signature", [
                'reference_signature' => 'data:image/png;base64,AAAA',
            ])
            ->assertOk()
            ->assertJsonPath('data.reference_signature', 'data:image/png;base64,AAAA');
    }

    public function test_pointage_arrivee_puis_depart_calcule_la_duree(): void
    {
        $tenant = $this->tenant();
        $employee = $this->employee($tenant);

        // Les réglages de détection sont neutralisés : ce cas porte sur la
        // durée, pas sur les anomalies, et les valeurs par défaut du tenant
        // signaleraient l'absence de signature et de précision GPS.
        $tenant->update([
            'signature_required' => false,
            'geolocation_required' => false,
            'late_threshold_minutes' => 1440,
        ]);

        $pointage = $this->actingAs($employee)->postJson('/api/pointages/arrival', [
            'arrival_lat' => -12.7806,
            'arrival_lng' => 45.2278,
        ])->assertCreated()->json('data');

        $this->assertSame('in_progress', $pointage['status']);
        $this->assertSame($employee->getKey(), $pointage['employee_id']);

        // Une seconde mission ouverte le même jour est refusée par l'index unique.
        $this->actingAs($employee)->postJson('/api/pointages/arrival')
            ->assertStatus(409)
            ->assertJsonPath('error.code', 'DUPLICATE_RESOURCE');

        $closed = $this->actingAs($employee)
            ->postJson("/api/pointages/{$pointage['id']}/departure")
            ->assertOk()
            ->json('data');

        $this->assertSame('completed', $closed['status']);
        $this->assertNotNull($closed['departure_timestamp']);
        $this->assertSame(0, $closed['duration_minutes']);

        // Le départ ne se pointe qu'une fois.
        $this->actingAs($employee)->postJson("/api/pointages/{$pointage['id']}/departure")
            ->assertStatus(409)
            ->assertJsonPath('error.code', 'POINTAGE_ALREADY_CLOSED');
    }

    public function test_un_employe_ne_peut_pas_pointer_pour_un_collegue(): void
    {
        $tenant = $this->tenant();
        $colleague = $this->employee($tenant);

        $this->actingAs($this->employee($tenant))
            ->postJson('/api/pointages/arrival', ['employee_id' => $colleague->getKey()])
            ->assertForbidden()
            ->assertJsonPath('error.code', 'FORBIDDEN');
    }

    public function test_seul_le_super_admin_gere_les_forfaits(): void
    {
        $tenant = $this->tenant();

        $this->actingAs($this->tenantAdmin($tenant))
            ->postJson('/api/plans', ['id' => 'pro', 'name' => 'Pro', 'monthly_price' => 99])
            ->assertForbidden();

        $this->actingAs($this->superAdmin())
            ->postJson('/api/plans', ['id' => 'pro', 'name' => 'Pro', 'monthly_price' => 99])
            ->assertCreated()
            ->assertJsonPath('data.id', 'pro');

        // Un tenant_admin peut lister les forfaits actifs.
        $this->actingAs($this->tenantAdmin($tenant))->getJson('/api/plans')->assertOk();
    }

    public function test_une_suppression_bloquee_par_une_cle_etrangere_renvoie_409(): void
    {
        $this->tenant();

        $this->actingAs($this->superAdmin())
            ->deleteJson('/api/plans/essentiel')
            ->assertStatus(409)
            ->assertJsonPath('error.code', 'RESOURCE_IN_USE');
    }

    public function test_un_tenant_admin_ne_peut_pas_creer_de_super_admin(): void
    {
        $tenant = $this->tenant();

        $this->actingAs($this->tenantAdmin($tenant))->postJson('/api/tenant/team', [
            'phone' => '0639998877',
            'role' => 'super_admin',
            'last_name' => 'Pirate',
            'first_name' => 'Escalade',
            'email' => 'pirate@karibu-dagoni.test',
        ])->assertForbidden();

        $created = $this->actingAs($this->tenantAdmin($tenant))->postJson('/api/tenant/team', [
            'phone' => '0639998878',
            'role' => 'employee',
            'last_name' => 'Said',
            'first_name' => 'Ali',
            'email' => 'said.ali@karibu-dagoni.test',
            'password' => 'motdepasse',
        ])->assertCreated()->json('data');

        $this->assertSame($tenant->getKey(), $created['tenant_id']);
        $this->assertArrayNotHasKey('password_hash', $created);

        // Le mot de passe transmis en clair est bien haché en base.
        $this->assertTrue(
            password_verify('motdepasse', (string) User::query()->find($created['id'])->password_hash),
        );
    }

    public function test_les_webhooks_sont_refuses_au_super_admin_et_ouverts_au_tenant_admin(): void
    {
        $tenant = $this->tenant();

        // Seule case de la matrice où le super_admin a moins de droits.
        $this->actingAs($this->superAdmin())->getJson('/api/tenant/webhooks')->assertForbidden();

        $created = $this->actingAs($this->tenantAdmin($tenant))->postJson('/api/tenant/webhooks', [
            'url' => 'https://si-tiers.example/hooks/karibu',
            'events' => ['pointage.departure'],
        ])->assertCreated()->json('data');

        // Le secret n'est montré qu'à la création, et son hash reste masqué.
        $this->assertArrayHasKey('secret', $created);
        $this->assertArrayNotHasKey('secret_hash', $created);

        $this->actingAs($this->tenantAdmin($tenant))
            ->getJson("/api/tenant/webhooks/{$created['id']}")
            ->assertOk()
            ->assertJsonMissingPath('data.secret')
            ->assertJsonMissingPath('data.secret_hash');
    }

    public function test_une_periode_de_paie_fermee_fige_ses_lignes(): void
    {
        $tenant = $this->tenant();
        $admin = $this->tenantAdmin($tenant);
        $employee = $this->employee($tenant);

        PayrollPeriod::create([
            'tenant_id' => $tenant->getKey(),
            'period' => '2026-08',
            'status' => 'closed',
            'closed_at' => now(),
        ]);

        $this->actingAs($admin)->postJson('/api/tenant/payroll/lines', [
            'employee_id' => $employee->getKey(),
            'period' => '2026-08',
            'canonical_code' => 'HN',
            'quantity_minutes' => 9000,
            'unit' => 'minutes',
        ])->assertStatus(409)->assertJsonPath('error.code', 'PERIOD_CLOSED');
    }

    public function test_la_ventilation_est_idempotente(): void
    {
        $tenant = $this->tenant();
        $admin = $this->tenantAdmin($tenant);
        $employee = $this->employee($tenant);

        $line = [
            'employee_id' => $employee->getKey(),
            'period' => '2026-09',
            'canonical_code' => 'HN',
            'quantity_minutes' => 9000,
            'unit' => 'minutes',
        ];

        $this->actingAs($admin)->postJson('/api/tenant/payroll/lines', $line)->assertCreated();

        $this->actingAs($admin)->postJson('/api/tenant/payroll/lines', $line)
            ->assertStatus(409)
            ->assertJsonPath('error.code', 'DUPLICATE_RESOURCE');
    }

    public function test_regler_une_facture(): void
    {
        $tenant = $this->tenant();

        $invoice = Invoice::create([
            'tenant_id' => $tenant->getKey(),
            'number' => 'F-2026-0001',
            'issued_on' => '2026-08-01',
            'due_on' => '2026-08-31',
            'amount_excl_tax' => 49,
            'amount_incl_tax' => 49,
        ]);

        $admin = $this->tenantAdmin($tenant);

        $this->actingAs($admin)->postJson("/api/invoices/{$invoice->getKey()}/pay")
            ->assertOk()->assertJsonPath('data.status', 'paid');

        $this->actingAs($admin)->postJson("/api/invoices/{$invoice->getKey()}/pay")
            ->assertStatus(409)->assertJsonPath('error.code', 'INVOICE_ALREADY_PAID');
    }

    public function test_les_journaux_et_la_matrice_sont_en_lecture_seule(): void
    {
        $super = $this->superAdmin();

        $this->actingAs($super)->getJson('/api/admin/audit')->assertOk();
        $this->actingAs($super)->postJson('/api/admin/audit', [])->assertMethodNotAllowed();

        $this->actingAs($super)->getJson('/api/admin/roles')->assertOk()->assertJsonPath('meta.total', 3);
        $this->actingAs($super)->postJson('/api/admin/roles', [])->assertMethodNotAllowed();
        $this->actingAs($super)->postJson('/api/admin/permissions', [])->assertMethodNotAllowed();
    }

    public function test_les_reponses_paginees_portent_leurs_metadonnees(): void
    {
        $tenant = $this->tenant();

        for ($i = 0; $i < 3; $i++) {
            Beneficiary::create(['tenant_id' => $tenant->getKey(), 'last_name' => "Nom{$i}", 'first_name' => 'Test']);
        }

        $this->actingAs($this->tenantAdmin($tenant))
            ->getJson('/api/tenant/beneficiaries?per_page=2')
            ->assertOk()
            ->assertJsonCount(2, 'data')
            ->assertJsonPath('meta.total', 3)
            ->assertJsonPath('meta.per_page', 2)
            ->assertJsonPath('meta.last_page', 2);
    }

    public function test_les_parametres_du_tenant_sont_lisibles_et_modifiables_par_son_admin(): void
    {
        $tenant = $this->tenant();
        $admin = $this->tenantAdmin($tenant);

        $this->actingAs($admin)->getJson('/api/tenant/settings')
            ->assertOk()->assertJsonPath('data.id', $tenant->getKey())
            // Les options du forfait voyagent avec : l'écran de réglages s'en
            // sert pour griser les champs hors forfait (géolocalisation, SMS).
            ->assertJsonPath('data.plan.options', ['advanced_reports', 'api_access', 'geolocation', 'pdf_export', 'sms']);

        $this->actingAs($admin)->patchJson('/api/tenant/settings', [
            'name' => 'Mlezi Maore Nord',
            'late_threshold_minutes' => 20,
        ])->assertOk()->assertJsonPath('data.late_threshold_minutes', 20);

        // Le reste du contrat exposé par l'écran de réglages du tenant.
        $this->actingAs($admin)->patchJson('/api/tenant/settings', [
            'signature_required' => true,
            'geolocation_required' => true,
            'sms_notifications' => false,
            'standard_start_time' => '08:00',
            'min_duration_minutes' => 30,
            'payroll_target_software' => 'generic',
            'payroll_management_mode' => null,
            'payroll_night_start' => '21:00',
            'payroll_night_end' => '06:00',
        ])->assertOk()
            ->assertJsonPath('data.signature_required', true)
            ->assertJsonPath('data.geolocation_required', true)
            ->assertJsonPath('data.sms_notifications', false)
            ->assertJsonPath('data.standard_start_time', '08:00:00')
            ->assertJsonPath('data.min_duration_minutes', 30)
            ->assertJsonPath('data.payroll_night_start', '21:00:00');

        // Les champs plateforme ne sont pas modifiables ici.
        $this->actingAs($admin)->patchJson('/api/tenant/settings', ['plan_id' => 'pro'])->assertOk();
        $this->assertSame('essentiel', $tenant->refresh()->plan_id);
    }

    public function test_un_employe_consulte_ses_autorisations(): void
    {
        $tenant = $this->tenant();

        $response = $this->actingAs($this->employee($tenant))->getJson('/api/auth/permissions')
            ->assertOk()
            ->assertJsonPath('data.role', 'employee');

        // Les slugs contiennent des points : on lit le tableau plutôt qu'un chemin JSON.
        $permissions = $response->json('data.permissions');

        $this->assertSame('own_account', $permissions['pointages.record']);
        $this->assertArrayHasKey('beneficiaries.list', $permissions);
        $this->assertArrayNotHasKey('pointages.list', $permissions);
    }
}

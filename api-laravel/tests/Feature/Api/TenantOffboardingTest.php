<?php

namespace Tests\Feature\Api;

use App\Models\Beneficiary;
use App\Models\Invoice;
use App\Models\PointageSession;
use App\Models\Tenant;
use App\Models\User;
use App\Services\Platform\GdprExecutor;

/**
 * Sortie de portefeuille d'un client : la suppression est un soft-delete
 * réversible, et la purge définitive est une anonymisation qui garde les
 * pièces comptables — jamais un DELETE physique, que les clés étrangères
 * RESTRICT (utilisateurs, pointages, factures) interdiraient de toute façon.
 */
class TenantOffboardingTest extends ApiTestCase
{
    public function test_la_suppression_est_un_soft_delete_reversible(): void
    {
        $tenant = $this->tenant();
        $admin = $this->superAdmin();

        $this->actingAs($admin)->deleteJson("/api/admin/tenants/{$tenant->getKey()}")->assertNoContent();

        // La fiche disparaît des listes et des lectures...
        $this->actingAs($admin)->getJson('/api/admin/tenants')->assertOk()
            ->assertJsonMissing(['id' => $tenant->getKey()]);
        $this->actingAs($admin)->getJson("/api/admin/tenants/{$tenant->getKey()}")->assertNotFound();

        // ...sans qu'aucune donnée liée ne soit perdue.
        $this->assertSoftDeleted('tenants', ['id' => $tenant->getKey()]);

        // Le rétablissement ramène la fiche et toutes ses données.
        $this->actingAs($admin)->postJson("/api/admin/tenants/{$tenant->getKey()}/restore")->assertOk();
        $this->assertNull($tenant->fresh()?->deleted_at);
        $this->actingAs($admin)->getJson("/api/admin/tenants/{$tenant->getKey()}")->assertOk();
    }

    public function test_un_tenant_non_supprime_ne_se_retablit_pas(): void
    {
        $tenant = $this->tenant();

        $this->actingAs($this->superAdmin())
            ->postJson("/api/admin/tenants/{$tenant->getKey()}/restore")
            ->assertNotFound();
    }

    public function test_la_purge_anonymise_sans_detruire_les_pieces_comptables(): void
    {
        $tenant = $this->tenant();
        $contact = $this->tenantAdmin($tenant);
        $employee = $this->employee($tenant);
        $tenant->update(['contact_user_id' => $contact->getKey()]);

        $beneficiary = Beneficiary::create([
            'tenant_id' => $tenant->getKey(),
            'last_name' => 'Saïd',
            'first_name' => 'Mariam',
            'address' => '12 rue des Bougainvilliers',
            'phone' => '+262 639 11 22 33',
            'notes' => 'Allergique aux chats',
        ]);

        $session = PointageSession::create([
            'tenant_id' => $tenant->getKey(),
            'employee_id' => $employee->getKey(),
            'beneficiary_id' => $beneficiary->getKey(),
            'employee_name' => $employee->full_name,
            'date' => '2026-08-10',
            'arrival_time' => '08:30:00',
            'arrival_timestamp' => '2026-08-10 08:30:00',
            'arrival_beneficiary_name' => 'Mariam Saïd',
            'departure_beneficiary_name' => 'Mariam Saïd',
        ]);

        $invoice = Invoice::create([
            'tenant_id' => $tenant->getKey(),
            'number' => 'FAC-2026-001',
            'issued_on' => '2026-08-31',
            'due_on' => '2026-09-30',
            'amount_excl_tax' => 1000,
            'amount_incl_tax' => 1000,
            'status' => 'issued',
        ]);

        $this->actingAs($this->superAdmin())
            ->postJson("/api/admin/tenants/{$tenant->getKey()}/anonymize")
            ->assertOk();

        // Comptes anonymisés : identité retirée, accès coupés, mêmes lignes.
        $employee->refresh();
        $this->assertSame(GdprExecutor::REDACTED, $employee->last_name);
        $this->assertSame(GdprExecutor::REDACTED, $employee->first_name);
        $this->assertSame('inactive', $employee->status);
        $this->assertNull($employee->password_hash);
        $this->assertStringStartsWith('anonymise+', (string) $employee->email);

        $contact->refresh();
        $this->assertSame(GdprExecutor::REDACTED, $contact->last_name);

        // Bénéficiaire anonymisé.
        $beneficiary->refresh();
        $this->assertSame(GdprExecutor::REDACTED, $beneficiary->last_name);
        $this->assertSame(GdprExecutor::REDACTED, $beneficiary->first_name);
        $this->assertNull($beneficiary->address);
        $this->assertNull($beneficiary->notes);
        $this->assertNull($beneficiary->reference_signature);

        // Les faits restent : pointage et facture toujours présents, les noms
        // recopiés sont anonymisés.
        $this->assertDatabaseHas('pointage_sessions', ['id' => $session->getKey()]);
        $this->assertDatabaseHas('invoices', ['id' => $invoice->getKey(), 'number' => 'FAC-2026-001']);
        $this->assertSame(GdprExecutor::REDACTED, $session->refresh()->employee_name);
        $this->assertSame(GdprExecutor::REDACTED, $session->arrival_beneficiary_name);
        $this->assertSame(GdprExecutor::REDACTED, $session->departure_beneficiary_name);
    }

    public function test_la_purge_sapplique_aussi_a_un_tenant_supprime(): void
    {
        $tenant = $this->tenant();
        $employee = $this->employee($tenant);

        $this->actingAs($this->superAdmin())->deleteJson("/api/admin/tenants/{$tenant->getKey()}")->assertNoContent();

        $this->actingAs($this->superAdmin())
            ->postJson("/api/admin/tenants/{$tenant->getKey()}/anonymize")
            ->assertOk();

        $employee->refresh();
        $this->assertSame(GdprExecutor::REDACTED, $employee->last_name);
    }

    public function test_la_purge_deterministe_peut_se_repasser_sans_erreur(): void
    {
        $tenant = $this->tenant();
        $employee = $this->employee($tenant);

        $admin = $this->superAdmin();
        $this->actingAs($admin)->postJson("/api/admin/tenants/{$tenant->getKey()}/anonymize")->assertOk();
        $this->actingAs($admin)->postJson("/api/admin/tenants/{$tenant->getKey()}/anonymize")->assertOk();

        $this->assertSame(GdprExecutor::REDACTED, $employee->refresh()->last_name);
    }

    public function test_un_tenant_admin_ne_purge_pas_un_autre_tenant(): void
    {
        $other = $this->tenant();
        $employee = $this->employee($other);

        // Un tenant_admin n'a pas le droit tenants.manage : la route le
        // refuse avant même le cloisonnement.
        $this->actingAs($this->tenantAdmin($this->tenant()))
            ->postJson("/api/admin/tenants/{$other->getKey()}/anonymize")
            ->assertForbidden();

        $this->assertNotSame(GdprExecutor::REDACTED, $employee->refresh()->last_name);
    }

    public function test_la_liste_masque_les_tenants_supprimes(): void
    {
        $tenant = $this->tenant();
        $kept = $this->tenant();

        $this->actingAs($this->superAdmin())->deleteJson("/api/admin/tenants/{$tenant->getKey()}")->assertNoContent();

        $response = $this->actingAs($this->superAdmin())->getJson('/api/admin/tenants')->assertOk();

        $ids = collect($response->json('data'))->pluck('id');
        $this->assertFalse($ids->contains($tenant->getKey()));
        $this->assertTrue($ids->contains($kept->getKey()));
    }
}

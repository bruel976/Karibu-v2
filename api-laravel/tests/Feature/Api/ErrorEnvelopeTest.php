<?php

namespace Tests\Feature\Api;

use App\Models\Beneficiary;

/**
 * Enveloppe d'erreur, limitation de débit et lecture de l'IP réelle.
 *
 * Les erreurs du framework — validation, route inconnue, verbe interdit — ne
 * doivent pas sortir sous une autre forme que celles des contrôleurs : les
 * clients n'ont qu'un seul format à connaître.
 */
class ErrorEnvelopeTest extends ApiTestCase
{
    public function test_une_validation_refusee_porte_l_enveloppe_du_projet(): void
    {
        $admin = $this->tenantAdmin($this->tenant());

        $response = $this->actingAs($admin)
            ->postJson('/api/tenant/beneficiaries', ['last_name' => ''])
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'VALIDATION_FAILED')
            ->assertJsonStructure(['error' => ['code', 'message', 'details']]);

        // La forme par défaut de Laravel ne doit plus apparaître.
        $response->assertJsonMissingPath('errors');
        $this->assertArrayNotHasKey('message', $response->json());
    }

    public function test_une_ressource_introuvable_porte_l_enveloppe_du_projet(): void
    {
        $tenantA = $this->tenant();
        $tenantB = $this->tenant();

        $other = Beneficiary::create([
            'tenant_id' => $tenantB->getKey(), 'last_name' => 'Autre', 'first_name' => 'Tenant',
        ]);

        // Modèle filtré par le scope global : introuvable, pas seulement interdit.
        $this->actingAs($this->tenantAdmin($tenantA))
            ->getJson("/api/tenant/beneficiaries/{$other->getKey()}")
            ->assertNotFound()
            ->assertJsonPath('error.code', 'RESOURCE_NOT_FOUND');

        // Route inexistante.
        $this->getJson('/api/route-qui-nexiste-pas')
            ->assertNotFound()
            ->assertJsonPath('error.code', 'RESOURCE_NOT_FOUND');
    }

    public function test_un_verbe_interdit_porte_l_enveloppe_du_projet(): void
    {
        $this->actingAs($this->superAdmin())
            ->postJson('/api/admin/audit', [])
            ->assertMethodNotAllowed()
            ->assertJsonPath('error.code', 'METHOD_NOT_ALLOWED');
    }

    public function test_une_requete_anonyme_porte_l_enveloppe_du_projet(): void
    {
        $this->getJson('/api/tenant/beneficiaries')
            ->assertUnauthorized()
            ->assertJsonPath('error.code', 'AUTHENTICATION_REQUIRED');
    }

    public function test_le_debit_des_routes_d_api_est_plafonne(): void
    {
        config(['api.debit.anonyme' => 3]);

        for ($i = 0; $i < 3; $i++) {
            $this->getJson('/api/health')->assertOk();
        }

        $this->getJson('/api/health')
            ->assertStatus(429)
            ->assertJsonPath('error.code', 'TOO_MANY_REQUESTS');
    }

    public function test_le_plafond_authentifie_compte_par_utilisateur_et_non_par_ip(): void
    {
        config(['api.debit.authentifie' => 2]);

        $tenant = $this->tenant();
        $first = $this->employee($tenant);
        $second = $this->employee($tenant);

        // Deux employés derrière la même sortie NAT ne doivent pas se bloquer.
        for ($i = 0; $i < 2; $i++) {
            $this->actingAs($first)->getJson('/api/pointages/mine')->assertOk();
        }

        $this->actingAs($first)->getJson('/api/pointages/mine')->assertStatus(429);
        $this->actingAs($second)->getJson('/api/pointages/mine')->assertOk();
    }

    public function test_l_ip_reelle_du_client_est_lue_derriere_le_reverse_proxy(): void
    {
        $employee = $this->employee($this->tenant());

        $this->actingAs($employee)
            ->putJson('/api/gdpr/consent', ['accepted' => true], ['X-Forwarded-For' => '203.0.113.9'])
            ->assertOk()
            ->assertJsonPath('data.ip', '203.0.113.9');
    }
}

<?php

namespace Tests\Feature\Api;

use App\Models\GdprRequest;
use App\Models\PointageSession;
use App\Models\Tenant;
use App\Models\User;
use App\Models\UserRefreshToken;
use App\Services\Platform\GdprExecutor;
use Illuminate\Support\Facades\Storage;

/**
 * Exécution des demandes RGPD : contenu de l'export, effets de l'anonymisation,
 * et ce qui est délibérément conservé.
 */
class GdprExecutionTest extends ApiTestCase
{
    private function pointage(Tenant $tenant, User $employee): PointageSession
    {
        return PointageSession::create([
            'tenant_id' => $tenant->getKey(),
            'employee_id' => $employee->getKey(),
            'employee_name' => 'Anrifia Maoulida',
            'date' => '2026-08-03',
            'location' => 'Kaweni',
            'arrival_time' => '08:00:00',
            'arrival_timestamp' => '2026-08-03 08:00:00',
            'arrival_employee_signature' => 'data:image/png;base64,AAAA',
            'departure_time' => '12:00:00',
            'departure_timestamp' => '2026-08-03 12:00:00',
            'status' => 'completed',
        ]);
    }

    public function test_un_export_rassemble_les_donnees_de_la_personne(): void
    {
        Storage::fake('local');

        $tenant = $this->tenant();
        $employee = $this->employee($tenant);
        $this->pointage($tenant, $employee);

        UserRefreshToken::create([
            'user_id' => $employee->getKey(),
            'token_hash' => hash('sha256', 'jeton'),
            'device_id' => 'pixel-8',
            'expires_at' => now()->addDays(30),
        ]);

        $demande = $this->actingAs($this->superAdmin())
            ->postJson('/api/admin/gdpr/requests', [
                'user_id' => $employee->getKey(),
                'type' => 'export',
            ])
            ->assertCreated()
            ->json('data');

        $processed = GdprRequest::query()->find($demande['id']);

        $this->assertSame('processed', $processed->status);
        $this->assertNotNull($processed->result_url);
        Storage::disk('local')->assertExists((string) $processed->result_url);

        $payload = json_decode(Storage::disk('local')->get((string) $processed->result_url), true);

        $this->assertSame($employee->getKey(), $payload['account']['id']);
        $this->assertCount(1, $payload['pointages']);
        $this->assertSame('Kaweni', $payload['pointages'][0]['location']);
        $this->assertCount(1, $payload['sessions']);
        $this->assertSame('pixel-8', $payload['sessions'][0]['device_id']);

        // Un secret d'authentification n'est pas une donnée à restituer.
        $this->assertArrayNotHasKey('password_hash', $payload['account']);
        // Ni le jeton de session, qui n'est de toute façon stocké que haché.
        $this->assertArrayNotHasKey('token_hash', $payload['sessions'][0]);
    }

    public function test_l_export_se_telecharge_en_json(): void
    {
        Storage::fake('local');

        $tenant = $this->tenant();
        $employee = $this->employee($tenant);
        $super = $this->superAdmin();

        $demande = $this->actingAs($super)
            ->postJson('/api/admin/gdpr/requests', ['user_id' => $employee->getKey(), 'type' => 'export'])
            ->json('data.id');

        $response = $this->actingAs($super)
            ->get("/api/admin/gdpr/requests/{$demande}/download")
            ->assertOk()
            ->assertHeader('Content-Type', 'application/json');

        $this->assertSame($employee->getKey(), json_decode($response->getContent(), true)['account']['id']);
    }

    public function test_une_suppression_anonymise_sans_effacer_les_faits(): void
    {
        Storage::fake('local');

        $tenant = $this->tenant();
        $employee = $this->employee($tenant);
        $pointage = $this->pointage($tenant, $employee);

        UserRefreshToken::create([
            'user_id' => $employee->getKey(),
            'token_hash' => hash('sha256', 'jeton'),
            'device_id' => 'pixel-8',
            'expires_at' => now()->addDays(30),
        ]);

        $this->actingAs($this->superAdmin())
            ->postJson('/api/admin/gdpr/requests', [
                'user_id' => $employee->getKey(),
                'type' => 'deletion',
            ])
            ->assertCreated();

        $employee->refresh();

        $this->assertSame(GdprExecutor::REDACTED, $employee->last_name);
        $this->assertSame(GdprExecutor::REDACTED, $employee->first_name);
        $this->assertSame('inactive', $employee->status);
        $this->assertNull($employee->password_hash);
        $this->assertNull($employee->digitised_signature);
        $this->assertStringNotContainsString('@karibu', (string) $employee->email);

        // Tous les accès sont coupés.
        $this->assertDatabaseCount('user_refresh_tokens', 0);

        // Le pointage reste — il porte la signature d'un tiers — mais le nom
        // recopié et la signature de l'employé sont retirés.
        $pointage->refresh();
        $this->assertSame(GdprExecutor::REDACTED, $pointage->employee_name);
        $this->assertNull($pointage->arrival_employee_signature);
        $this->assertSame('2026-08-03', $pointage->date->toDateString());
        $this->assertSame(240, $pointage->duration_minutes);
    }

    public function test_une_anonymisation_peut_etre_rejouee_sans_conflit_d_unicite(): void
    {
        Storage::fake('local');

        $tenant = $this->tenant();
        $premier = $this->employee($tenant);
        $second = $this->employee($tenant);
        $super = $this->superAdmin();

        foreach ([$premier, $second] as $employee) {
            $this->actingAs($super)
                ->postJson('/api/admin/gdpr/requests', ['user_id' => $employee->getKey(), 'type' => 'deletion'])
                ->assertCreated();
        }

        // Téléphone et adresse sont uniques : deux anonymisations ne doivent pas
        // se heurter sur la même valeur de remplacement.
        $this->assertNotSame($premier->fresh()->phone, $second->fresh()->phone);
        $this->assertNotSame($premier->fresh()->email, $second->fresh()->email);
    }

    public function test_l_anonymisation_est_tracee_au_journal_d_audit(): void
    {
        Storage::fake('local');

        $tenant = $this->tenant();
        $employee = $this->employee($tenant);

        $this->actingAs($this->superAdmin())
            ->postJson('/api/admin/gdpr/requests', ['user_id' => $employee->getKey(), 'type' => 'deletion'])
            ->assertCreated();

        $this->assertDatabaseHas('audit_logs', [
            'action' => 'gdpr.anonymized',
            'target_id' => $employee->getKey(),
        ]);
    }

    public function test_une_suppression_ne_produit_pas_de_fichier_a_telecharger(): void
    {
        Storage::fake('local');

        $tenant = $this->tenant();
        $employee = $this->employee($tenant);
        $super = $this->superAdmin();

        $demande = $this->actingAs($super)
            ->postJson('/api/admin/gdpr/requests', ['user_id' => $employee->getKey(), 'type' => 'deletion'])
            ->json('data.id');

        $this->actingAs($super)
            ->getJson("/api/admin/gdpr/requests/{$demande}/download")
            ->assertStatus(409)
            ->assertJsonPath('error.code', 'NOT_AN_EXPORT');
    }

    public function test_un_tenant_admin_ne_declenche_pas_de_demande_rgpd(): void
    {
        $tenant = $this->tenant();

        $this->actingAs($this->tenantAdmin($tenant))
            ->postJson('/api/admin/gdpr/requests', [
                'user_id' => $this->employee($tenant)->getKey(),
                'type' => 'export',
            ])
            ->assertForbidden();
    }
}

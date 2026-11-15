<?php

namespace Tests\Feature\Api;

use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use PHPUnit\Framework\Attributes\DataProvider;

/**
 * Durcissement des entrées : bornes des champs base64, cible des webhooks et
 * résolution du tenant sur les tables sans modèle Eloquent.
 */
class InputHardeningTest extends ApiTestCase
{
    public function test_une_signature_trop_volumineuse_est_refusee(): void
    {
        $tenant = $this->tenant();
        $employee = $this->employee($tenant);

        $limit = (int) config('api.taille_max.signature');
        $this->assertGreaterThan(0, $limit, 'La borne des signatures doit être configurée.');

        $beneficiary = $this->actingAs($this->tenantAdmin($tenant))
            ->postJson('/api/tenant/beneficiaries', ['last_name' => 'Ali', 'first_name' => 'Said'])
            ->assertCreated()->json('data.id');

        $this->actingAs($employee)
            ->putJson("/api/tenant/beneficiaries/{$beneficiary}/signature", [
                'reference_signature' => str_repeat('A', $limit + 1),
            ])
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'VALIDATION_FAILED');

        $this->actingAs($employee)
            ->putJson("/api/tenant/beneficiaries/{$beneficiary}/signature", [
                'reference_signature' => str_repeat('A', 128),
            ])
            ->assertOk();
    }

    public function test_une_photo_de_pointage_trop_volumineuse_est_refusee(): void
    {
        config(['api.taille_max.photo' => 64]);

        $employee = $this->employee($this->tenant());

        $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', ['arrival_photo' => str_repeat('A', 65)])
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'VALIDATION_FAILED');

        $this->actingAs($employee)
            ->postJson('/api/pointages/arrival', ['arrival_photo' => str_repeat('A', 64)])
            ->assertCreated();
    }

    /**
     * @return list<array{string}>
     */
    public static function urlsInternes(): array
    {
        return [
            'http en clair' => ['http://si-tiers.example/hooks/karibu'],
            'boucle locale' => ['https://127.0.0.1/hooks/karibu'],
            'nom de la machine locale' => ['https://localhost/hooks/karibu'],
            'métadonnées de l\'hébergeur' => ['https://169.254.169.254/latest/meta-data/'],
            'réseau privé' => ['https://10.0.0.5/hooks/karibu'],
            'réseau Docker' => ['https://172.17.0.1/hooks/karibu'],
            'boucle locale IPv6' => ['https://[::1]/hooks/karibu'],
        ];
    }

    #[DataProvider('urlsInternes')]
    public function test_un_webhook_ne_peut_pas_viser_le_reseau_interne(string $url): void
    {
        $this->actingAs($this->tenantAdmin($this->tenant()))
            ->postJson('/api/tenant/webhooks', ['url' => $url, 'events' => ['pointage.departure']])
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'VALIDATION_FAILED')
            ->assertJsonValidationErrors(['url'], 'error.details');
    }

    public function test_un_webhook_vers_un_hote_public_reste_accepte(): void
    {
        $admin = $this->tenantAdmin($this->tenant());

        $webhook = $this->actingAs($admin)->postJson('/api/tenant/webhooks', [
            'url' => 'https://si-tiers.example/hooks/karibu',
            'events' => ['pointage.departure'],
        ])->assertCreated()->json('data');

        // La modification est soumise au même contrôle que la création.
        $this->actingAs($admin)
            ->patchJson("/api/tenant/webhooks/{$webhook['id']}", ['url' => 'https://192.168.1.10/hooks'])
            ->assertUnprocessable();
    }

    public function test_les_options_desactivees_refusent_un_tenant_inconnu(): void
    {
        $super = $this->superAdmin();

        $this->actingAs($super)->getJson('/api/tenant/options')
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'TENANT_REQUIRED');

        $unknown = (string) Str::uuid();

        // Sans ce contrôle, l'insertion partait en violation de clé étrangère.
        $this->actingAs($super)
            ->postJson("/api/tenant/options?tenant_id={$unknown}", ['option_slug' => $this->option()])
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'TENANT_UNKNOWN');

        $tenant = $this->tenant();

        $this->actingAs($super)
            ->postJson("/api/tenant/options?tenant_id={$tenant->getKey()}", ['option_slug' => $this->option()])
            ->assertCreated()
            ->assertJsonPath('data.0', 'exports-paie');
    }

    private function option(string $slug = 'exports-paie'): string
    {
        DB::table('platform_options')->insertOrIgnore([
            'slug' => $slug,
            'name' => 'Exports de paie',
            'is_active' => true,
        ]);

        return $slug;
    }
}

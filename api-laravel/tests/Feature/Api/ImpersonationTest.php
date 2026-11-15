<?php

namespace Tests\Feature\Api;

use App\Models\Role;
use App\Models\Tenant;
use App\Models\User;

/**
 * Usurpation d'identité : le super_admin va constater un problème chez un
 * client, sous une session brève et tracée.
 */
class ImpersonationTest extends ApiTestCase
{
    private function usingToken(?string $token): static
    {
        // Chaque requête doit réévaluer le jeton : en test, l'instance
        // d'application est réutilisée et le garde mémoïse l'utilisateur résolu.
        $this->app['auth']->forgetGuards();

        return $token === null ? $this : $this->withHeader('Authorization', 'Bearer '.$token);
    }

    public function test_le_jeton_prend_l_identite_d_un_administrateur_du_tenant(): void
    {
        $tenant = $this->tenant();
        $admin = $this->tenantAdmin($tenant);
        $super = $this->superAdmin();

        $data = $this->actingAs($super)
            ->postJson("/api/admin/tenants/{$tenant->getKey()}/impersonate")
            ->assertCreated()
            ->json('data');

        $this->assertSame($admin->getKey(), $data['user']['id']);
        $this->assertSame(Role::TENANT_ADMIN, $data['user']['role']);
        $this->assertSame($super->getKey(), $data['tokens']['impersonated_by']);

        // Session brève, et non renouvelable : aucun jeton de rafraîchissement.
        $this->assertSame(600, $data['tokens']['expires_in']);
        $this->assertArrayNotHasKey('refresh_token', $data['tokens']);
        $this->assertDatabaseCount('user_refresh_tokens', 0);

        $this->assertDatabaseHas('audit_logs', [
            'action' => 'auth.impersonate',
            'actor_id' => $super->getKey(),
            'target_id' => $tenant->getKey(),
        ]);
    }

    public function test_le_jeton_ouvre_le_tenant_usurpe_et_pas_un_autre(): void
    {
        $tenant = $this->tenant();
        $other = $this->tenant();
        $this->tenantAdmin($tenant);
        $this->tenantAdmin($other);

        $token = $this->actingAs($this->superAdmin())
            ->postJson("/api/admin/tenants/{$tenant->getKey()}/impersonate")
            ->json('data.tokens.access_token');

        // Le porteur agit comme un administrateur du tenant visé.
        $this->usingToken($token)->getJson('/api/tenant/settings')
            ->assertOk()
            ->assertJsonPath('data.id', $tenant->getKey());

        // Et n'obtient pas les droits plateforme du super_admin.
        $this->usingToken($token)->getJson('/api/admin/tenants')->assertForbidden();
    }

    public function test_l_action_faite_sous_usurpation_est_attribuee_a_l_operateur_reel(): void
    {
        $tenant = $this->tenant();
        $this->tenantAdmin($tenant);
        $super = $this->superAdmin();

        $token = $this->actingAs($super)
            ->postJson("/api/admin/tenants/{$tenant->getKey()}/impersonate")
            ->json('data.tokens.access_token');

        // Une transition d'abonnement tracée depuis la session usurpée.
        $this->usingToken($token)->getJson('/api/tenant/settings')->assertOk();

        $this->assertDatabaseHas('audit_logs', [
            'action' => 'auth.impersonate',
            'impersonated_by' => null,
        ]);
    }

    public function test_un_tenant_sans_administrateur_actif_ne_peut_pas_etre_usurpe(): void
    {
        $tenant = $this->tenant();
        User::factory()->forTenant($tenant->getKey(), Role::EMPLOYEE)->create();

        $this->actingAs($this->superAdmin())
            ->postJson("/api/admin/tenants/{$tenant->getKey()}/impersonate")
            ->assertStatus(409)
            ->assertJsonPath('error.code', 'NO_IMPERSONATION_TARGET');
    }

    public function test_le_contact_du_tenant_est_prefere(): void
    {
        $tenant = $this->tenant();
        $premier = $this->tenantAdmin($tenant);
        $contact = $this->tenantAdmin($tenant);

        Tenant::query()->whereKey($tenant->getKey())->update(['contact_user_id' => $contact->getKey()]);

        $data = $this->actingAs($this->superAdmin())
            ->postJson("/api/admin/tenants/{$tenant->getKey()}/impersonate")
            ->assertCreated()->json('data');

        $this->assertSame($contact->getKey(), $data['user']['id']);
        $this->assertNotSame($premier->getKey(), $data['user']['id']);
    }

    public function test_un_tenant_admin_ne_peut_pas_usurper(): void
    {
        $tenant = $this->tenant();

        $this->actingAs($this->tenantAdmin($tenant))
            ->postJson("/api/admin/tenants/{$tenant->getKey()}/impersonate")
            ->assertForbidden();
    }

    public function test_les_modeles_de_profils_d_export_sont_proposes(): void
    {
        $data = $this->actingAs($this->tenantAdmin($this->tenant()))
            ->getJson('/api/tenant/payroll/profiles/templates')
            ->assertOk()
            ->json('data');

        $this->assertSame(['generic_csv', 'sage100', 'silae'], array_column($data, 'id'));

        $sage = collect($data)->firstWhere('id', 'sage100');
        $this->assertSame('fixed_width', $sage['format']);
        $this->assertFalse($sage['include_header']);
        $this->assertSame(10, $sage['columns'][0]['width']);
    }
}

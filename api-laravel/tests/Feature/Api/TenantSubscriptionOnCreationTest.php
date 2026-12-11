<?php

namespace Tests\Feature\Api;

use App\Models\Subscription;

/**
 * Un tenant créé actif avec son forfait et son échéance est un client qui
 * paie : son abonnement s'ouvre avec lui et alimente le MRR de la plateforme.
 */
class TenantSubscriptionOnCreationTest extends ApiTestCase
{
    public function test_un_tenant_cree_actif_ouvre_son_abonnement_et_le_mrr(): void
    {
        $plan = $this->plan();
        $admin = $this->superAdmin();

        $id = $this->actingAs($admin)->postJson('/api/admin/tenants', [
            'code' => 'client-actif',
            'name' => 'Client Actif',
            'address' => 'Mamoudzou',
            'plan_id' => $plan,
            'expires_on' => '2027-06-30',
            'status' => 'active',
        ])->assertCreated()->json('data.id');

        $subscription = Subscription::query()->withoutGlobalScope('tenant')->where('tenant_id', $id)->sole();

        $this->assertSame($plan, $subscription->plan_id);
        $this->assertSame('active', $subscription->status);
        $this->assertSame('2027-06-30', $subscription->ends_on?->toDateString());

        // L'abonnement se pilote aussitôt, et le tableau de bord le compte.
        $this->actingAs($admin)->patchJson("/api/admin/subscriptions/tenant/{$id}/suspend")->assertOk();
        $this->actingAs($admin)->patchJson("/api/admin/subscriptions/tenant/{$id}/reactivate")->assertOk();

        $this->actingAs($admin)->getJson('/api/admin/dashboard')
            ->assertOk()
            ->assertJsonPath('data.active_subscriptions', 1)
            ->assertJsonPath('data.mrr', '49.00');
    }

    public function test_un_tenant_en_essai_n_ouvre_pas_d_abonnement(): void
    {
        $id = $this->actingAs($this->superAdmin())->postJson('/api/admin/tenants', [
            'code' => 'client-essai',
            'name' => 'Client Essai',
            'address' => 'Mamoudzou',
            'plan_id' => $this->plan(),
            'expires_on' => '2027-06-30',
        ])->assertCreated()->json('data.id');

        $this->assertSame(
            0,
            Subscription::query()->withoutGlobalScope('tenant')->where('tenant_id', $id)->count(),
        );
    }

    public function test_la_liste_des_tenants_porte_leur_effectif_d_employes(): void
    {
        $tenant = $this->tenant();
        $this->employee($tenant);
        $this->employee($tenant);
        $this->tenantAdmin($tenant);

        $this->actingAs($this->superAdmin())->getJson('/api/admin/tenants')
            ->assertOk()
            ->assertJsonPath('data.0.employees', 2);
    }
}

<?php

namespace Tests\Feature\Api;

use App\Models\Subscription;
use App\Models\Tenant;
use Illuminate\Support\Facades\DB;

/**
 * Cycle de vie des abonnements et agrégats de la plateforme.
 *
 * Ces routes sont réservées au super_admin par la matrice : le cloisonnement est
 * donc levé à dessein, et vérifié ici.
 */
class SubscriptionLifecycleTest extends ApiTestCase
{
    private function plans(): void
    {
        DB::table('plans')->insertOrIgnore([
            ['id' => 'essentiel', 'name' => 'Essentiel', 'monthly_price' => 49, 'is_active' => true],
            ['id' => 'pro', 'name' => 'Pro', 'monthly_price' => 99, 'is_active' => true],
        ]);
    }

    /**
     * Souscrit par la route : c'est le service qui fige l'instantané de MRR sur
     * le tenant, créer la ligne en base à la main le contournerait.
     */
    private function subscribe(Tenant $tenant, string $planId = 'essentiel', ?string $endsOn = null): Subscription
    {
        $this->plans();

        $id = $this->actingAs($this->superAdmin())->postJson('/api/admin/subscriptions', [
            'tenant_id' => $tenant->getKey(),
            'plan_id' => $planId,
            'starts_on' => now()->subMonth()->toDateString(),
            'ends_on' => $endsOn ?? now()->addMonths(2)->toDateString(),
            'status' => 'active',
        ])->assertCreated()->json('data.id');

        return Subscription::withoutGlobalScopes()->findOrFail($id);
    }

    public function test_l_abonnement_courant_d_un_tenant_se_lit_par_son_tenant(): void
    {
        $tenant = $this->tenant();
        $this->subscribe($tenant, 'pro');

        $this->actingAs($this->superAdmin())
            ->getJson("/api/admin/subscriptions/tenant/{$tenant->getKey()}")
            ->assertOk()
            ->assertJsonPath('data.plan_id', 'pro')
            ->assertJsonPath('data.plan.name', 'Pro');
    }

    public function test_un_tenant_sans_abonnement_renvoie_404(): void
    {
        $tenant = $this->tenant();

        $this->actingAs($this->superAdmin())
            ->getJson("/api/admin/subscriptions/tenant/{$tenant->getKey()}")
            ->assertNotFound()
            ->assertJsonPath('error.code', 'SUBSCRIPTION_NOT_FOUND');
    }

    public function test_changer_de_forfait_recale_le_mrr_du_tenant(): void
    {
        $tenant = $this->tenant();
        $this->subscribe($tenant, 'essentiel');
        $super = $this->superAdmin();

        $this->actingAs($super)
            ->patchJson("/api/admin/subscriptions/tenant/{$tenant->getKey()}/plan", ['plan_id' => 'pro'])
            ->assertOk()
            ->assertJsonPath('data.plan_id', 'pro');

        // La colonne mrr n'était alimentée par personne : elle l'est maintenant.
        $this->assertSame('99.00', $tenant->refresh()->mrr);

        // Rejouer le même forfait est refusé.
        $this->actingAs($super)
            ->patchJson("/api/admin/subscriptions/tenant/{$tenant->getKey()}/plan", ['plan_id' => 'pro'])
            ->assertStatus(409)
            ->assertJsonPath('error.code', 'SAME_PLAN');

        $this->assertDatabaseHas('audit_logs', ['action' => 'subscription.plan_changed']);
    }

    public function test_le_renouvellement_part_de_l_echeance_si_elle_est_devant(): void
    {
        $tenant = $this->tenant();
        $sub = $this->subscribe($tenant, 'essentiel', now()->addDays(10)->toDateString());

        $this->actingAs($this->superAdmin())
            ->patchJson("/api/admin/subscriptions/tenant/{$tenant->getKey()}/renew", ['days' => 30])
            ->assertOk()
            ->assertJsonPath('data.status', 'active');

        // 10 jours restants + 30 = 40, et l'échéance du tenant suit.
        $this->assertSame(now()->addDays(40)->toDateString(), $sub->refresh()->ends_on->toDateString());
        $this->assertSame(now()->addDays(40)->toDateString(), $tenant->refresh()->expires_on->toDateString());
    }

    public function test_le_renouvellement_d_un_abonnement_expire_part_d_aujourd_hui(): void
    {
        $tenant = $this->tenant();
        $sub = $this->subscribe($tenant, 'essentiel', now()->subDays(20)->toDateString());

        $this->actingAs($this->superAdmin())
            ->patchJson("/api/admin/subscriptions/tenant/{$tenant->getKey()}/renew", ['days' => 30])
            ->assertOk();

        // La période écoulée n'est pas offerte.
        $this->assertSame(now()->addDays(30)->toDateString(), $sub->refresh()->ends_on->toDateString());
    }

    public function test_suspendre_puis_reactiver(): void
    {
        $tenant = $this->tenant();
        $this->subscribe($tenant, 'pro');
        $super = $this->superAdmin();

        $this->actingAs($super)->patchJson("/api/admin/subscriptions/tenant/{$tenant->getKey()}/suspend")
            ->assertOk()->assertJsonPath('data.status', 'suspended');

        // L'instantané du tenant ne bouge pas — c'est son engagement — mais
        // l'abonnement suspendu sort des agrégats.
        $this->assertSame('99.00', $tenant->refresh()->mrr);
        $this->assertSame('0.00', $this->actingAs($super)
            ->getJson('/api/admin/subscriptions/stats')->json('data.mrr'));

        $this->actingAs($super)->patchJson("/api/admin/subscriptions/tenant/{$tenant->getKey()}/suspend")
            ->assertStatus(409)->assertJsonPath('error.code', 'ALREADY_SUSPENDED');

        $this->actingAs($super)->patchJson("/api/admin/subscriptions/tenant/{$tenant->getKey()}/reactivate")
            ->assertOk()->assertJsonPath('data.status', 'active');

        $this->assertSame('99.00', $this->actingAs($super)
            ->getJson('/api/admin/subscriptions/stats')->json('data.mrr'));

        $this->actingAs($super)->patchJson("/api/admin/subscriptions/tenant/{$tenant->getKey()}/reactivate")
            ->assertStatus(409)->assertJsonPath('error.code', 'ALREADY_ACTIVE');
    }

    public function test_les_echeances_proches_sont_listees(): void
    {
        $proche = $this->tenant();
        $lointain = $this->tenant();

        $this->subscribe($proche, 'essentiel', now()->addDays(5)->toDateString());
        $this->subscribe($lointain, 'pro', now()->addDays(200)->toDateString());

        $data = $this->actingAs($this->superAdmin())
            ->getJson('/api/admin/subscriptions/expiring?days=30')
            ->assertOk()
            ->json('data');

        $this->assertCount(1, $data);
        $this->assertSame($proche->getKey(), $data[0]['tenant_id']);
    }

    public function test_les_statistiques_et_les_analytics_s_accordent(): void
    {
        $a = $this->tenant();
        $b = $this->tenant();
        $this->subscribe($a, 'essentiel');
        $this->subscribe($b, 'pro');
        $super = $this->superAdmin();

        $stats = $this->actingAs($super)->getJson('/api/admin/subscriptions/stats')->assertOk()->json('data');

        $this->assertSame('148.00', $stats['mrr']);       // 49 + 99
        $this->assertSame('1776.00', $stats['arr']);      // 148 x 12
        $this->assertSame(2, $stats['par_statut']['active']);
        $this->assertCount(2, $stats['par_forfait']);

        $mrr = $this->actingAs($super)->getJson('/api/admin/analytics/mrr')->assertOk()->json('data');
        $this->assertSame($stats['mrr'], $mrr['mrr']);
        $this->assertSame(2, $mrr['active_subscriptions']);
        $this->assertSame('74.00', $mrr['average_per_tenant']);

        $repartition = $this->actingAs($super)
            ->getJson('/api/admin/analytics/plan-distribution')->assertOk()->json('data');
        $this->assertSame(2, $repartition['total']);
        $this->assertEquals(50, $repartition['distribution'][0]['share']);

        // Le tableau de bord plateforme lit le même MRR.
        $this->actingAs($super)->getJson('/api/admin/dashboard')
            ->assertOk()->assertJsonPath('data.mrr', $stats['mrr']);
    }

    public function test_ces_routes_sont_fermees_au_tenant_admin(): void
    {
        $tenant = $this->tenant();
        $this->subscribe($tenant);
        $admin = $this->tenantAdmin($tenant);

        $this->actingAs($admin)->getJson('/api/admin/subscriptions/stats')->assertForbidden();
        $this->actingAs($admin)->getJson('/api/admin/analytics/mrr')->assertForbidden();
        $this->actingAs($admin)
            ->patchJson("/api/admin/subscriptions/tenant/{$tenant->getKey()}/suspend")
            ->assertForbidden();
    }
}

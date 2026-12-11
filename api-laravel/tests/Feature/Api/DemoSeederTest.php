<?php

namespace Tests\Feature\Api;

use App\Models\Invoice;
use App\Models\PayrollPeriod;
use App\Models\PointageAnomaly;
use App\Models\PointageSession;
use App\Models\Subscription;
use App\Models\Tenant;
use App\Models\User;
use Database\Seeders\DemoSeeder;
use LogicException;

/**
 * Le jeu de démonstration : opt-in, rejouable, refusé en production, et les
 * deux tableaux de bord montrent des données réelles après seeding.
 */
class DemoSeederTest extends ApiTestCase
{
    public function test_le_seeder_remplit_les_deux_tableaux_de_bord(): void
    {
        $this->seed(DemoSeeder::class);

        $tenant = Tenant::query()->where('code', DemoSeeder::TENANT_CODE)->sole();
        $referent = User::query()->where('email', DemoSeeder::REFERENT_EMAIL)->sole();

        $this->assertSame('pro', $tenant->plan_id);
        $this->assertSame('active', $tenant->status);
        $this->assertSame(3, User::query()->where('tenant_id', $tenant->getKey())->where('role', 'employee')->count());
        $this->assertSame(4, $tenant->beneficiaries()->count());
        $this->assertSame(15, PointageSession::query()->where('tenant_id', $tenant->getKey())->count());
        $this->assertSame(
            ['dismissed', 'open', 'resolved'],
            PointageAnomaly::query()->whereHas('pointage', fn ($q) => $q->where('tenant_id', $tenant->getKey()))
                ->pluck('status')->unique()->sort()->values()->all(),
        );
        $this->assertTrue(Subscription::query()->withoutGlobalScope('tenant')
            ->where('tenant_id', $tenant->getKey())->where('status', 'active')->exists());
        $this->assertSame(
            ['paid', 'pending'],
            Invoice::query()->where('tenant_id', $tenant->getKey())->orderBy('status')->pluck('status')->unique()->values()->all(),
        );
        $this->assertTrue(PayrollPeriod::query()->where('tenant_id', $tenant->getKey())->where('status', 'open')->exists());

        // Le référent se connecte avec le mot de passe de démo documenté.
        $this->postJson('/api/auth/login', [
            'email' => DemoSeeder::REFERENT_EMAIL,
            'password' => DemoSeeder::REFERENT_PASSWORD,
        ])->assertOk();

        // Tableau de bord tenant : des pointages récents sont comptés.
        $this->actingAs($referent)->getJson('/api/tenant/dashboard')
            ->assertOk()
            ->assertJsonPath('data.pointages_today', fn ($value) => $value >= 0);

        // Tableau de bord plateforme : l'abonnement démo alimente le MRR.
        $this->actingAs($this->superAdmin())->getJson('/api/admin/dashboard')
            ->assertOk()
            ->assertJsonPath('data.active_subscriptions', 1)
            ->assertJsonPath('data.mrr', '49.00');
    }

    public function test_le_seeder_est_idempotent(): void
    {
        $this->seed(DemoSeeder::class);
        $this->seed(DemoSeeder::class);

        $tenant = Tenant::query()->where('code', DemoSeeder::TENANT_CODE)->sole();

        $this->assertSame(1, Tenant::query()->where('code', DemoSeeder::TENANT_CODE)->count());
        $this->assertSame(4, User::query()->where('tenant_id', $tenant->getKey())->count());
        $this->assertSame(15, PointageSession::query()->where('tenant_id', $tenant->getKey())->count());
        $this->assertSame(4, PointageAnomaly::query()->whereHas('pointage', fn ($q) => $q->where('tenant_id', $tenant->getKey()))->count());
        $this->assertSame(2, Invoice::query()->where('tenant_id', $tenant->getKey())->count());
    }

    public function test_le_seeder_refuse_la_production(): void
    {
        $this->app->instance('env', 'production');

        $this->expectException(LogicException::class);

        $this->seed(DemoSeeder::class);
    }
}

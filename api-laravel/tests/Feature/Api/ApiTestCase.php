<?php

namespace Tests\Feature\Api;

use App\Models\Permission;
use App\Models\Role;
use App\Models\Tenant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Tests\TestCase;

/**
 * Socle des tests d'API : fabrique un tenant, un forfait et les utilisateurs des
 * trois rôles.
 */
abstract class ApiTestCase extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();

        Permission::flushCache();
    }

    /**
     * Forfait de test, accordant par défaut toutes les options du catalogue :
     * un cas qui ne parle pas d'options ne doit pas se heurter à un refus de
     * souscription. Les cas qui portent sur les options passent la liste
     * qu'ils veulent.
     *
     * @param  list<string>|null  $options
     */
    protected function plan(string $id = 'essentiel', ?array $options = null): string
    {
        DB::table('plans')->insertOrIgnore([
            'id' => $id,
            'name' => Str::title($id),
            'monthly_price' => 49,
            'is_active' => true,
        ]);

        $options ??= ['sms', 'advanced_reports', 'pdf_export', 'geolocation', 'api_access'];

        DB::table('plan_options')->insertOrIgnore(
            array_map(fn (string $slug) => ['plan_id' => $id, 'option_slug' => $slug], $options),
        );

        return $id;
    }

    /**
     * @param  list<string>|null  $options  options accordées par le forfait
     */
    protected function tenant(?string $code = null, ?array $options = null): Tenant
    {
        $plan = $options === null ? $this->plan() : $this->plan('essentiel-'.md5(implode(',', $options)), $options);

        return Tenant::create([
            'code' => $code ?? 'KD-'.Str::upper(Str::random(6)),
            'name' => 'Mlezi Maore',
            'address' => 'Mamoudzou',
            'plan_id' => $plan,
            'expires_on' => '2027-01-01',
        ]);
    }

    protected function superAdmin(): User
    {
        return User::factory()->create();
    }

    protected function tenantAdmin(Tenant $tenant): User
    {
        return User::factory()->forTenant($tenant->getKey(), Role::TENANT_ADMIN)->create();
    }

    protected function employee(Tenant $tenant): User
    {
        return User::factory()->employee($tenant->getKey())->create();
    }
}

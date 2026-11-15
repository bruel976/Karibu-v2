<?php

namespace Tests\Feature;

use App\Models\Permission;
use App\Models\Role;
use App\Models\User;
use Database\Seeders\PermissionMatrixSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Gate;
use Illuminate\Support\Facades\Route;
use Illuminate\Support\Str;
use Tests\TestCase;

class PermissionMatrixTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();

        Permission::flushCache();
    }

    private function currentUser(string $role): User
    {
        if ($role === Role::SUPER_ADMIN) {
            return User::factory()->create();
        }

        DB::table('plans')->insertOrIgnore([
            'id' => 'essentiel',
            'name' => 'Essentiel',
            'monthly_price' => 49,
        ]);

        $tenantId = (string) Str::uuid();

        DB::table('tenants')->insert([
            'id' => $tenantId,
            'code' => 'KD-'.Str::upper(Str::random(6)),
            'name' => 'Mlezi Maore',
            'address' => 'Mamoudzou',
            'plan_id' => 'essentiel',
            'expires_on' => '2027-01-01',
        ]);

        return User::factory()->forTenant($tenantId, $role)->create();
    }

    public function test_les_trois_roles_de_la_matrice_sont_charges_par_les_migrations(): void
    {
        $this->assertSame(
            ['super_admin', 'tenant_admin', 'employee'],
            Role::orderBy('level')->pluck('id')->all(),
        );

        $this->assertSame('Administrateur du tenant', Role::find(Role::TENANT_ADMIN)->label);
        $this->assertSame('Son tenant uniquement, accès complet', Role::find(Role::TENANT_ADMIN)->scope);
    }

    public function test_toutes_les_lignes_de_la_matrice_sont_en_base(): void
    {
        $this->assertCount(count(PermissionMatrixSeeder::PERMISSIONS), Permission::all());

        $assignments = collect(PermissionMatrixSeeder::PERMISSIONS)
            ->sum(fn (array $permission) => count($permission['roles']));

        $this->assertSame($assignments, DB::table('permission_role')->count());
    }

    public function test_le_seeder_est_idempotent(): void
    {
        $before = DB::table('permission_role')->count();

        (new PermissionMatrixSeeder)->run();
        (new PermissionMatrixSeeder)->run();

        $this->assertSame($before, DB::table('permission_role')->count());
        $this->assertCount(count(PermissionMatrixSeeder::PERMISSIONS), Permission::all());
    }

    public function test_un_employe_pointe_mais_ne_voit_pas_tous_les_pointages(): void
    {
        $employee = $this->currentUser(Role::EMPLOYEE);

        $this->assertTrue($employee->hasPermission('pointages.record'));
        $this->assertTrue($employee->hasPermission('pointages.view-own'));
        $this->assertTrue($employee->hasPermission('beneficiaries.list'));
        $this->assertFalse($employee->hasPermission('pointages.list'));
        $this->assertFalse($employee->hasPermission('beneficiaries.manage'));
        $this->assertFalse($employee->hasPermission('payroll.exports.run'));
        $this->assertFalse($employee->hasPermission('admin.dashboard'));

        // La portée dit au contrôleur de restreindre aux données de l'employé.
        $this->assertSame(
            PermissionMatrixSeeder::SCOPE_OWN_ACCOUNT,
            $employee->scopeFor('pointages.record'),
        );
    }

    public function test_un_tenant_admin_gere_son_tenant_mais_pas_la_plateforme(): void
    {
        $admin = $this->currentUser(Role::TENANT_ADMIN);

        $this->assertTrue($admin->hasPermission('tenant.settings.update'));
        $this->assertTrue($admin->hasPermission('employees.create'));
        $this->assertTrue($admin->hasPermission('payroll.lines.generate'));
        $this->assertTrue($admin->hasPermission('invoices.pay'));
        $this->assertFalse($admin->hasPermission('tenants.manage'));
        $this->assertFalse($admin->hasPermission('admin.audit.view'));
        $this->assertFalse($admin->hasPermission('plans.manage'));
        $this->assertFalse($admin->hasPermission('admin.invoices.list'));
    }

    public function test_les_droits_de_l_ancien_tenant_manager_sont_dans_tenant_admin(): void
    {
        $this->assertNull(Role::find('tenant_manager'));
        $this->assertNotContains('tenant_manager', User::ROLES);

        $admin = $this->currentUser(Role::TENANT_ADMIN);

        $this->assertTrue($admin->hasPermission('pointages.list'));
        $this->assertTrue($admin->hasPermission('reports.generate'));
        $this->assertTrue($admin->hasPermission('team.manage'));
    }

    public function test_les_webhooks_du_tenant_sont_refuses_au_super_admin(): void
    {
        // Seule case de la matrice où le super_admin a moins de droits.
        $this->assertTrue($this->currentUser(Role::TENANT_ADMIN)->hasPermission('tenant.webhooks.manage'));
        $this->assertFalse($this->currentUser(Role::SUPER_ADMIN)->hasPermission('tenant.webhooks.manage'));
    }

    public function test_les_ressources_publiques_sont_marquees_comme_telles(): void
    {
        $this->assertTrue(Permission::isPublic('health.view'));
        $this->assertTrue(Permission::isPublic('plans.public.view'));
        $this->assertTrue(Permission::isPublic('checkout.fake.use'));
        $this->assertTrue(Permission::isPublic('api-docs.view'));

        $this->assertFalse(Permission::isPublic('plans.list'));
        $this->assertFalse(Permission::isPublic('admin.dashboard'));
    }

    public function test_les_gates_utilisent_la_matrice(): void
    {
        $employee = $this->currentUser(Role::EMPLOYEE);

        $this->assertTrue($employee->can('pointages.record'));
        $this->assertFalse($employee->can('admin.dashboard'));
        $this->assertTrue(Gate::forUser($employee)->allows('beneficiaries.list'));
        $this->assertTrue(Gate::forUser($employee)->denies('beneficiaries.manage'));
    }

    public function test_une_ability_hors_matrice_reste_geree_par_les_gates_classiques(): void
    {
        Gate::define('_test.ability-hors-matrice', fn () => true);

        $this->assertTrue($this->currentUser(Role::EMPLOYEE)->can('_test.ability-hors-matrice'));
    }

    public function test_le_middleware_permission_protege_les_routes(): void
    {
        Route::middleware('permission:pointages.list')
            ->get('/_test/pointages', fn () => response()->json(['data' => 'ok']));

        $this->getJson('/_test/pointages')
            ->assertUnauthorized()
            ->assertJsonPath('error.code', 'AUTHENTICATION_REQUIRED');

        $this->actingAs($this->currentUser(Role::EMPLOYEE))
            ->getJson('/_test/pointages')
            ->assertForbidden()
            ->assertJsonPath('error.code', 'FORBIDDEN')
            ->assertJsonPath('error.details.permissions', ['pointages.list']);

        $this->actingAs($this->currentUser(Role::TENANT_ADMIN))
            ->getJson('/_test/pointages')
            ->assertOk()
            ->assertJsonPath('data', 'ok');
    }

    public function test_le_middleware_accepte_plusieurs_permissions_et_laisse_passer_le_public(): void
    {
        Route::middleware('permission:admin.invoices.list,invoices.list')
            ->get('/_test/invoices', fn () => response()->json(['data' => 'invoices']));

        Route::middleware('permission:health.view')
            ->get('/_test/health', fn () => response()->json(['data' => 'up']));

        $this->actingAs($this->currentUser(Role::TENANT_ADMIN))
            ->getJson('/_test/invoices')
            ->assertOk();

        $this->actingAs($this->currentUser(Role::EMPLOYEE))
            ->getJson('/_test/invoices')
            ->assertForbidden();

        // Ressource publique : accessible sans authentification.
        $this->getJson('/_test/health')->assertOk()->assertJsonPath('data', 'up');
    }

    public function test_un_role_inconnu_est_refuse_par_la_cle_etrangere(): void
    {
        $this->expectException(\PDOException::class);

        User::factory()->create(['role' => 'root']);
    }
}

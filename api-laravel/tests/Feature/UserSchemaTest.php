<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;
use PDOException;
use Tests\TestCase;

class UserSchemaTest extends TestCase
{
    use RefreshDatabase;

    private function createTenant(): string
    {
        $id = (string) Str::uuid();

        DB::table('plans')->insertOrIgnore([
            'id' => 'essentiel',
            'name' => 'Essentiel',
            'monthly_price' => 49,
        ]);

        DB::table('tenants')->insert([
            'id' => $id,
            'code' => 'KD-'.Str::upper(Str::random(6)),
            'name' => 'Mlezi Maore',
            'address' => 'Mamoudzou',
            'plan_id' => 'essentiel',
            'expires_on' => '2027-01-01',
        ]);

        return $id;
    }

    public function test_un_utilisateur_recoit_une_cle_uuid_et_les_defauts_de_la_table(): void
    {
        $user = User::factory()->employee($this->createTenant())->create();

        $this->assertTrue(Str::isUuid($user->id));
        $this->assertFalse($user->getIncrementing());
        $this->assertSame('string', $user->getKeyType());
        $this->assertSame('active', $user->fresh()->status);
        $this->assertFalse($user->fresh()->password_reset_required);
    }

    public function test_le_mot_de_passe_est_hache_dans_password_hash(): void
    {
        $user = User::factory()->create(['password_hash' => 'motdepasse']);

        $this->assertSame('password_hash', $user->getAuthPasswordName());
        $this->assertTrue(Hash::check('motdepasse', $user->getAuthPassword()));
        $this->assertArrayNotHasKey('password_hash', $user->toArray());
    }

    public function test_un_super_admin_ne_peut_pas_etre_rattache_a_un_tenant(): void
    {
        $this->expectException(PDOException::class);

        User::factory()->forTenant($this->createTenant(), 'super_admin')->create();
    }

    public function test_un_role_tenant_exige_un_tenant(): void
    {
        $this->expectException(PDOException::class);

        User::factory()->create(['role' => 'employee', 'tenant_id' => null]);
    }

    public function test_le_matricule_de_paie_est_unique_par_tenant(): void
    {
        $tenant = $this->createTenant();

        User::factory()->forTenant($tenant)->create(['payroll_number' => 'MAT001']);

        $this->expectException(PDOException::class);

        User::factory()->forTenant($tenant)->create(['payroll_number' => 'MAT001']);
    }

    public function test_le_telephone_est_unique_sur_toute_la_plateforme(): void
    {
        User::factory()->create(['phone' => '0639123456']);

        $this->expectException(PDOException::class);

        User::factory()->forTenant($this->createTenant())->create(['phone' => '0639123456']);
    }

    public function test_l_adresse_email_est_obligatoire_et_unique(): void
    {
        User::factory()->create(['email' => 'ops@karibu-dagoni.test']);

        $this->expectException(PDOException::class);

        User::factory()->forTenant($this->createTenant())->create(['email' => 'ops@karibu-dagoni.test']);
    }

    public function test_l_adresse_email_est_normalisee_en_minuscules(): void
    {
        // L'unicité ne doit pas dépendre de la casse saisie sur un clavier de
        // téléphone, ni la recherche du compte au moment de la connexion.
        $user = User::factory()->create(['email' => '  Ops.Karibu@Example.COM ']);

        $this->assertSame('ops.karibu@example.com', $user->refresh()->email);
    }

    public function test_une_adresse_de_remplacement_n_est_pas_joignable(): void
    {
        $reachable = User::factory()->create(['email' => 'said@karibu-dagoni.test']);
        $placeholder = User::factory()->create(['email' => 'sans-adresse-0639112233@karibu-dagoni.invalid']);

        $this->assertTrue($reachable->emailIsReachable());
        $this->assertFalse($placeholder->emailIsReachable());
    }
}

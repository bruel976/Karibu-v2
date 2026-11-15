<?php

namespace Tests\Feature\Api;

use App\Models\Role;
use App\Models\User;
use Illuminate\Support\Facades\Http;

/**
 * Politique de mot de passe et rotation imposée.
 *
 * Le seuil suit le rayon d'action du rôle, la longueur se compte en octets
 * parce que c'est ce que bcrypt lit, et password_reset_required contraint
 * réellement l'accès au lieu d'être un simple signal envoyé au client.
 */
class PasswordPolicyTest extends ApiTestCase
{
    public function test_le_seuil_de_longueur_suit_le_role(): void
    {
        $tenant = $this->tenant();

        // Dix caractères suffisent à un employé.
        $employee = User::factory()->employee($tenant->getKey())
            ->create(['password_hash' => 'ancienmotdepasse']);

        $this->actingAs($employee)->postJson('/api/auth/change-password', [
            'mot_de_passe_actuel' => 'ancienmotdepasse',
            'nouveau_mot_de_passe' => 'dixcaract1',
        ])->assertOk();

        // Il en faut douze à un tenant_admin, qui ouvre tout le dossier du tenant.
        $admin = User::factory()->forTenant($tenant->getKey(), Role::TENANT_ADMIN)
            ->create(['password_hash' => 'ancienmotdepasse']);

        $this->actingAs($admin)->postJson('/api/auth/change-password', [
            'mot_de_passe_actuel' => 'ancienmotdepasse',
            'nouveau_mot_de_passe' => 'onzecarac12',
        ])
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'VALIDATION_FAILED')
            ->assertJsonValidationErrors(['nouveau_mot_de_passe'], 'error.details');

        $this->actingAs($admin)->postJson('/api/auth/change-password', [
            'mot_de_passe_actuel' => 'ancienmotdepasse',
            'nouveau_mot_de_passe' => 'douzecarac12',
        ])->assertOk();
    }

    public function test_la_longueur_maximale_se_compte_en_octets(): void
    {
        $employee = User::factory()->employee($this->tenant()->getKey())
            ->create(['password_hash' => 'ancienmotdepasse']);

        // Quarante caractères, mais quatre-vingts octets : une règle max: les
        // aurait comptés comme quarante, et bcrypt aurait tronqué en silence.
        $accented = str_repeat('é', 40);

        $this->assertSame(40, mb_strlen($accented));
        $this->assertSame(80, strlen($accented));

        $this->actingAs($employee)->postJson('/api/auth/change-password', [
            'mot_de_passe_actuel' => 'ancienmotdepasse',
            'nouveau_mot_de_passe' => $accented,
        ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors(['nouveau_mot_de_passe'], 'error.details');

        $this->actingAs($employee)->postJson('/api/auth/change-password', [
            'mot_de_passe_actuel' => 'ancienmotdepasse',
            'nouveau_mot_de_passe' => str_repeat('é', 36),
        ])->assertOk();
    }

    public function test_la_creation_d_un_compte_suit_le_role_vise(): void
    {
        $admin = $this->tenantAdmin($this->tenant());

        $account = fn (string $phone, string $role, string $password) => [
            'phone' => $phone, 'role' => $role, 'last_name' => 'Said', 'first_name' => 'Ali',
            'email' => "{$phone}@karibu-dagoni.test", 'password' => $password,
        ];

        $this->actingAs($admin)
            ->postJson('/api/tenant/team', $account('0639111001', 'tenant_admin', 'onzecarac12'))
            ->assertUnprocessable()
            ->assertJsonValidationErrors(['password'], 'error.details');

        $this->actingAs($admin)
            ->postJson('/api/tenant/team', $account('0639111002', 'employee', 'dixcaract1'))
            ->assertCreated();
    }

    public function test_un_mot_de_passe_compromis_est_refuse_aux_seuls_administrateurs(): void
    {
        config(['api.mot_de_passe.verifier_compromission' => true]);

        $password = 'correcthorsebatterystaple';
        $fingerprint = strtoupper(sha1($password));

        Http::fake(['api.pwnedpasswords.com/*' => Http::response(substr($fingerprint, 5).':4242')]);

        $admin = $this->tenantAdmin($this->tenant());

        $account = fn (string $phone, string $role) => [
            'phone' => $phone, 'role' => $role, 'last_name' => 'Said', 'first_name' => 'Ali',
            'email' => "{$phone}@karibu-dagoni.test", 'password' => $password,
        ];

        $this->actingAs($admin)
            ->postJson('/api/tenant/team', $account('0639112001', 'tenant_admin'))
            ->assertUnprocessable()
            ->assertJsonValidationErrors(['password'], 'error.details');

        // Le contrôle ne vise que les rôles d'administration.
        $this->actingAs($admin)
            ->postJson('/api/tenant/team', $account('0639112002', 'employee'))
            ->assertCreated();
    }

    public function test_une_invitation_applique_la_politique_sans_reveler_le_compte(): void
    {
        $tenant = $this->tenant();
        $admin = $this->tenantAdmin($tenant);

        $invited = User::factory()->forTenant($tenant->getKey(), Role::TENANT_ADMIN)
            ->invitation()->create(['phone' => '0639113001']);

        $code = $this->actingAs($admin)
            ->postJson('/api/tenant/invitations', ['user_id' => $invited->getKey()])
            ->assertCreated()->json('data.invitation_code');

        // Sans code valide, la réponse reste la même quelle que soit la
        // faiblesse du mot de passe : la politique ne trahit pas le compte.
        $this->postJson('/api/auth/invitation/accept', [
            'phone' => '0639113001',
            'invitation_code' => 'FAUXCODE',
            'mot_de_passe' => 'court',
        ])
            ->assertUnauthorized()
            ->assertJsonPath('error.code', 'INVALID_INVITATION');

        // Avec le bon code, le seuil du rôle s'applique.
        $this->postJson('/api/auth/invitation/accept', [
            'phone' => '0639113001',
            'invitation_code' => $code,
            'mot_de_passe' => 'onzecarac12',
        ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors(['mot_de_passe'], 'error.details');

        $this->postJson('/api/auth/invitation/accept', [
            'phone' => '0639113001',
            'invitation_code' => $code,
            'mot_de_passe' => 'douzecarac12',
        ])->assertOk();
    }

    public function test_une_rotation_imposee_bloque_reellement_le_compte(): void
    {
        $tenant = $this->tenant();

        $admin = User::factory()->forTenant($tenant->getKey(), Role::TENANT_ADMIN)
            ->create(['password_hash' => 'ancienmotdepasse', 'password_reset_required' => true]);

        $this->actingAs($admin)->getJson('/api/tenant/beneficiaries')
            ->assertForbidden()
            ->assertJsonPath('error.code', 'PASSWORD_RESET_REQUIRED');

        // Les routes qui permettent d'en sortir restent ouvertes.
        $this->actingAs($admin)->getJson('/api/auth/me')->assertOk();

        $this->actingAs($admin)->postJson('/api/auth/change-password', [
            'mot_de_passe_actuel' => 'ancienmotdepasse',
            'nouveau_mot_de_passe' => 'nouveaumotdepassesolide',
        ])->assertOk();

        $this->assertFalse((bool) $admin->refresh()->password_reset_required);

        $this->actingAs($admin->refresh())->getJson('/api/tenant/beneficiaries')->assertOk();
    }
}

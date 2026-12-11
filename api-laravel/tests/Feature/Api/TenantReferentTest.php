<?php

namespace Tests\Feature\Api;

use App\Models\Role;
use App\Models\User;
use Illuminate\Support\Facades\Mail;

/**
 * Provisionnement du compte référent à la création d'un tenant : le
 * super_admin transmet les identifiants du référent avec le tenant, et le
 * compte tenant_admin est créé sans mot de passe — la première connexion se
 * fait par code à usage unique.
 *
 * Le bloc référent se répercute aussi en modification : présent dans le
 * PATCH, il met à jour le contact existant, sans recréer de compte ni
 * relancer d'invitation.
 */
class TenantReferentTest extends ApiTestCase
{
    public function test_la_creation_avec_referent_provisionne_un_admin_sans_mot_de_passe(): void
    {
        Mail::fake();
        $plan = $this->plan();

        $response = $this->actingAs($this->superAdmin())->postJson('/api/admin/tenants', [
            'code' => 'clinique-mamoudzou',
            'name' => 'Clinique du Lagon',
            'address' => '12 rue des Bougainvilliers, 97600 Mamoudzou',
            'plan_id' => $plan,
            'expires_on' => '2027-06-30',
            'referent_first_name' => 'Amina',
            'referent_last_name' => 'Abdallah',
            'referent_email' => 'Amina@Example.COM',
            'referent_phone' => '+262 639 11 22 33',
        ])->assertCreated();

        $tenantId = $response->json('data.id');

        // L'adresse est normalisée en minuscules par le modèle User.
        $user = User::query()->where('email', 'amina@example.com')->firstOrFail();

        $this->assertSame(Role::TENANT_ADMIN, $user->role);
        $this->assertSame($tenantId, $user->tenant_id);
        $this->assertSame('active', $user->status);
        $this->assertNull($user->password_hash);
        $this->assertSame('+262 639 11 22 33', $user->phone);

        // Le référent est posé comme contact du tenant.
        $this->assertDatabaseHas('tenants', [
            'id' => $tenantId,
            'contact_user_id' => $user->getKey(),
        ]);

        // Le compte sans mot de passe se connecte par OTP : la demande de
        // code passe, et le mail contenant le code est réellement parti.
        $this->postJson('/api/auth/otp/request', ['identifiant' => 'amina@example.com'])
            ->assertAccepted();

        Mail::assertSentCount(1);
    }

    public function test_la_creation_sans_referent_ne_provisionne_aucun_compte(): void
    {
        $plan = $this->plan();

        $response = $this->actingAs($this->superAdmin())->postJson('/api/admin/tenants', [
            'code' => 'sans-referent',
            'name' => 'Cabinet Sans Référent',
            'address' => 'Mamoudzou',
            'plan_id' => $plan,
            'expires_on' => '2027-06-30',
        ])->assertCreated();

        $this->assertNull($response->json('data.contact_user_id'));
        $this->assertSame(0, User::query()->where('tenant_id', $response->json('data.id'))->count());
    }

    public function test_un_referent_partiel_est_refuse(): void
    {
        $plan = $this->plan();

        $response = $this->actingAs($this->superAdmin())->postJson('/api/admin/tenants', [
            'code' => 'referent-partiel',
            'name' => 'Cabinet Partiel',
            'address' => 'Mamoudzou',
            'plan_id' => $plan,
            'expires_on' => '2027-06-30',
            'referent_email' => 'seul@example.com',
        ])->assertUnprocessable();

        // L'enveloppe d'erreur de l'API porte les champs sous error.details.
        $details = $response->json('error.details');

        foreach (['referent_first_name', 'referent_last_name', 'referent_phone'] as $field) {
            $this->assertArrayHasKey($field, $details);
        }

        // Rien n'a été créé : ni tenant, ni compte — il n'y a que le super_admin.
        $this->assertDatabaseMissing('tenants', ['code' => 'referent-partiel']);
        $this->assertSame(1, User::query()->count());
    }

    public function test_un_identifiant_de_referent_deja_pris_est_refuse_avant_toute_creation(): void
    {
        Mail::fake();
        $plan = $this->plan();
        $existing = $this->tenantAdmin($this->tenant());

        $response = $this->actingAs($this->superAdmin())->postJson('/api/admin/tenants', [
            'code' => 'doublon-referent',
            'name' => 'Cabinet Doublon',
            'address' => 'Mamoudzou',
            'plan_id' => $plan,
            'expires_on' => '2027-06-30',
            'referent_first_name' => 'Said',
            'referent_last_name' => 'Ali',
            'referent_email' => (string) $existing->email,
            'referent_phone' => '+262 639 44 55 66',
        ])->assertUnprocessable();

        $this->assertArrayHasKey('referent_email', $response->json('error.details'));

        // Le tenant n'existe pas : la validation unique a précédé l'insertion.
        $this->assertDatabaseMissing('tenants', ['code' => 'doublon-referent']);
        $this->assertSame(2, User::query()->count());
    }

    public function test_la_modification_avec_referent_met_a_jour_le_contact_existant(): void
    {
        $tenant = $this->tenant();
        $contact = $this->tenantAdmin($tenant);
        $tenant->update(['contact_user_id' => $contact->getKey()]);
        $plan = $this->plan();

        $response = $this->actingAs($this->superAdmin())->patchJson("/api/admin/tenants/{$tenant->getKey()}", [
            'name' => $tenant->name,
            'plan_id' => $plan,
            'referent_first_name' => 'Nouveau',
            'referent_last_name' => 'Référent',
            'referent_email' => 'nouveau.referent@example.com',
            'referent_phone' => '+262 639 77 88 99',
        ])->assertOk();

        // Même compte, mêmes identifiants de liaison : la mise à jour ne
        // provisionne pas un second tenant_admin.
        $this->assertSame($contact->getKey(), $response->json('data.contact_user_id'));
        $this->assertSame('nouveau.referent@example.com', $response->json('data.contact_user.email'));
        $this->assertSame('Nouveau', $response->json('data.contact_user.first_name'));
        $this->assertSame(1, User::query()->where('tenant_id', $tenant->getKey())->count());

        // L'identifiant du contact renvoyé correspond bien à la base.
        $this->assertDatabaseHas('users', [
            'id' => $contact->getKey(),
            'email' => 'nouveau.referent@example.com',
            'phone' => '+262 639 77 88 99',
        ]);
    }

    public function test_la_modification_sans_referent_ne_touche_pas_au_contact(): void
    {
        $tenant = $this->tenant();
        $contact = $this->tenantAdmin($tenant);
        $plan = $this->plan();

        $this->actingAs($this->superAdmin())->patchJson("/api/admin/tenants/{$tenant->getKey()}", [
            'name' => 'Nom renommé',
            'plan_id' => $plan,
        ])->assertOk();

        $this->assertDatabaseHas('users', [
            'id' => $contact->getKey(),
            'email' => $contact->email,
        ]);
    }

    public function test_un_referent_modifie_avec_un_email_pris_est_refuse(): void
    {
        $tenant = $this->tenant();
        $contact = $this->tenantAdmin($tenant);
        $tenant->update(['contact_user_id' => $contact->getKey()]);
        $plan = $this->plan();
        $existing = $this->tenantAdmin($this->tenant());

        $response = $this->actingAs($this->superAdmin())->patchJson("/api/admin/tenants/{$tenant->getKey()}", [
            'name' => $tenant->name,
            'plan_id' => $plan,
            'referent_first_name' => 'Said',
            'referent_last_name' => 'Ali',
            'referent_email' => (string) $existing->email,
            'referent_phone' => (string) $contact->phone,
        ])->assertUnprocessable();

        $this->assertArrayHasKey('referent_email', $response->json('error.details'));

        // Le contact d'origine est intact.
        $this->assertDatabaseHas('users', [
            'id' => $contact->getKey(),
            'email' => $contact->email,
        ]);
    }
}

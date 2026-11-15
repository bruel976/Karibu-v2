<?php

namespace Tests\Feature\Api;

use App\Mail\TestEmail;
use App\Models\PlatformSetting;
use App\Services\Platform\PlatformSettingsService;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Mail;

/**
 * Réglages de la plateforme : masquage des secrets, écriture partielle,
 * sous-ensemble public et test du compte d'envoi.
 */
class PlatformSettingsTest extends ApiTestCase
{
    private function stored(array $overrides = []): PlatformSetting
    {
        return PlatformSetting::query()->updateOrCreate(
            ['key' => PlatformSetting::KEY],
            $overrides,
        );
    }

    public function test_les_reglages_par_defaut_sont_servis_sans_ligne_en_base(): void
    {
        $data = $this->actingAs($this->superAdmin())
            ->getJson('/api/admin/settings')
            ->assertOk()
            ->json('data');

        $this->assertSame('email', $data['otp_mode']);
        $this->assertSame(587, $data['smtp']['port']);
        $this->assertFalse($data['smtp']['configured']);
        $this->assertSame('', $data['smtp']['password']);
    }

    public function test_les_secrets_sont_masques_a_la_lecture(): void
    {
        $this->stored([
            'smtp_host' => 'smtp.example.yt',
            'smtp_user' => 'envoi@example.yt',
            'smtp_password' => 'motdepasse-tres-secret',
            'twilio_sid' => 'AC1234567890abcdef',
            'twilio_auth_token' => 'jeton-secret',
            'twilio_from' => '+262639000000',
        ]);

        $data = $this->actingAs($this->superAdmin())
            ->getJson('/api/admin/settings')
            ->assertOk()
            ->json('data');

        $this->assertSame(PlatformSettingsService::MASK, $data['smtp']['password']);
        $this->assertTrue($data['smtp']['configured']);
        $this->assertSame('AC1234'.PlatformSettingsService::MASK, $data['twilio']['sid']);
        $this->assertSame(PlatformSettingsService::MASK, $data['twilio']['auth_token']);
        $this->assertTrue($data['twilio']['configured']);

        // Le corps de la réponse ne contient aucun des secrets en clair.
        $body = json_encode($data);
        $this->assertStringNotContainsString('motdepasse-tres-secret', $body);
        $this->assertStringNotContainsString('jeton-secret', $body);
        $this->assertStringNotContainsString('7890abcdef', $body);
    }

    public function test_les_secrets_sont_chiffres_au_repos(): void
    {
        $this->stored(['smtp_password' => 'motdepasse-tres-secret']);

        $raw = (string) DB::table('platform_settings')
            ->where('key', PlatformSetting::KEY)
            ->value('smtp_password');

        $this->assertNotSame('motdepasse-tres-secret', $raw);
        $this->assertStringNotContainsString('motdepasse', $raw);
    }

    public function test_l_ecriture_est_partielle_et_laisse_le_reste_intact(): void
    {
        $this->stored(['smtp_host' => 'smtp.example.yt', 'smtp_user' => 'envoi@example.yt']);

        $this->actingAs($this->superAdmin())
            ->putJson('/api/admin/settings', ['smtp' => ['port' => 465, 'secure' => true]])
            ->assertOk()
            ->assertJsonPath('data.smtp.port', 465)
            ->assertJsonPath('data.smtp.secure', true)
            ->assertJsonPath('data.smtp.host', 'smtp.example.yt')
            ->assertJsonPath('data.smtp.user', 'envoi@example.yt');
    }

    public function test_un_secret_renvoye_masque_ne_detruit_pas_celui_en_base(): void
    {
        $this->stored(['smtp_host' => 'smtp.example.yt', 'smtp_password' => 'motdepasse-tres-secret']);

        $this->actingAs($this->superAdmin())
            ->putJson('/api/admin/settings', [
                'smtp' => ['password' => PlatformSettingsService::MASK, 'user' => 'autre@example.yt'],
            ])
            ->assertOk()
            ->assertJsonPath('data.smtp.user', 'autre@example.yt');

        $this->assertSame(
            'motdepasse-tres-secret',
            PlatformSetting::query()->find(PlatformSetting::KEY)->smtp_password,
        );
    }

    public function test_un_secret_vide_efface_celui_en_base(): void
    {
        $this->stored(['smtp_password' => 'motdepasse-tres-secret']);

        $this->actingAs($this->superAdmin())
            ->putJson('/api/admin/settings', ['smtp' => ['password' => '']])
            ->assertOk()
            ->assertJsonPath('data.smtp.password', '');

        $this->assertNull(PlatformSetting::query()->find(PlatformSetting::KEY)->smtp_password);
    }

    public function test_le_mode_otp_est_contraint_a_la_liste(): void
    {
        $this->actingAs($this->superAdmin())
            ->putJson('/api/admin/settings', ['otp_mode' => 'pigeon'])
            ->assertStatus(422);
    }

    public function test_un_numero_de_contact_mal_forme_est_refuse(): void
    {
        $this->actingAs($this->superAdmin())
            ->putJson('/api/admin/settings', ['contact' => ['phone' => '06 39 00 ; DROP']])
            ->assertStatus(422);
    }

    public function test_la_lecture_publique_ne_livre_que_le_mode_et_les_coordonnees(): void
    {
        $this->stored([
            'otp_mode' => 'email',
            'smtp_host' => 'smtp.example.yt',
            'smtp_password' => 'motdepasse-tres-secret',
            'contact_email' => 'contact@karibu-dagoni.yt',
            'contact_phone' => '+262 639 00 00 00',
            'contact_location' => 'Mamoudzou',
        ]);

        // Sans jeton : la route est publique.
        $data = $this->getJson('/api/admin/settings/public')
            ->assertOk()
            ->json('data');

        $this->assertSame(['otp_mode', 'contact'], array_keys($data));
        $this->assertSame('Mamoudzou', $data['contact']['location']);
        $this->assertStringNotContainsString('smtp', json_encode($data));
    }

    public function test_un_tenant_admin_ne_lit_pas_les_reglages_de_la_plateforme(): void
    {
        $tenant = $this->tenant();

        $this->actingAs($this->tenantAdmin($tenant))
            ->getJson('/api/admin/settings')
            ->assertForbidden();

        $this->actingAs($this->tenantAdmin($tenant))
            ->putJson('/api/admin/settings', ['otp_mode' => 'email'])
            ->assertForbidden();
    }

    public function test_les_reglages_ne_sont_pas_lisibles_sans_authentification(): void
    {
        $this->getJson('/api/admin/settings')->assertUnauthorized();
    }

    public function test_le_test_d_envoi_utilise_le_compte_configure(): void
    {
        Mail::fake();

        $this->stored(['smtp_host' => 'smtp.example.yt', 'smtp_from' => 'Karibu <no-reply@example.yt>']);

        $this->actingAs($this->superAdmin())
            ->postJson('/api/admin/settings/test-email', ['to' => 'Ops@Example.YT'])
            ->assertOk()
            ->assertJsonPath('data.success', true)
            // L'adresse est normalisée avant l'envoi.
            ->assertJsonPath('data.to', 'ops@example.yt')
            ->assertJsonPath('data.transport', 'platform');

        Mail::assertSent(TestEmail::class, fn (TestEmail $mail) => $mail->hasTo('ops@example.yt'));
    }

    public function test_le_test_d_envoi_est_refuse_sans_compte_configure(): void
    {
        Mail::fake();

        $this->actingAs($this->superAdmin())
            ->postJson('/api/admin/settings/test-email', ['to' => 'ops@example.yt'])
            ->assertStatus(422)
            ->assertJsonPath('error.code', 'SMTP_NOT_CONFIGURED');

        Mail::assertNothingSent();
    }

    public function test_une_adresse_de_test_invalide_est_refusee(): void
    {
        $this->actingAs($this->superAdmin())
            ->postJson('/api/admin/settings/test-email', ['to' => 'pas-une-adresse'])
            ->assertStatus(422);
    }

    public function test_l_ecriture_est_tracee_au_journal_d_audit(): void
    {
        $actor = $this->superAdmin();

        $this->actingAs($actor)
            ->putJson('/api/admin/settings', ['otp_mode' => 'email'])
            ->assertOk();

        $this->assertDatabaseHas('audit_logs', [
            'actor_id' => $actor->getKey(),
            'action' => 'platform.settings.updated',
        ]);
    }
}

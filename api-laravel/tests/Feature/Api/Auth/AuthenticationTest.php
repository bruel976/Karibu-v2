<?php

namespace Tests\Feature\Api\Auth;

use App\Contracts\SmsSender;
use App\Mail\OtpCode;
use App\Models\AuditLog;
use App\Models\PlatformSetting;
use App\Models\Role;
use App\Models\User;
use App\Models\UserRefreshToken;
use Firebase\JWT\JWT;
use Illuminate\Support\Facades\Mail;
use Tests\Feature\Api\ApiTestCase;

/**
 * Parcours d'authentification : mot de passe, OTP, invitation, renouvellement et
 * déconnexion, ainsi que la protection réelle des routes par le jeton.
 */
class AuthenticationTest extends ApiTestCase
{
    /**
     * Messages SMS capturés à la place d'un envoi réel.
     *
     * @var list<array{phone: string, message: string}>
     */
    private array $sms = [];

    protected function setUp(): void
    {
        parent::setUp();

        $this->sms = [];

        Mail::fake();

        $this->app->instance(SmsSender::class, new class($this->sms) implements SmsSender
        {
            /**
             * @param  list<array{phone: string, message: string}>  $sms
             */
            public function __construct(private array &$sms) {}

            public function send(string $phone, string $message): void
            {
                $this->sms[] = ['phone' => $phone, 'message' => $message];
            }
        });
    }

    /**
     * Prépare une requête portant ce jeton.
     *
     * Les tests réutilisent la même instance d'application d'une requête à
     * l'autre, et le garde mémoïse l'utilisateur qu'il a résolu. Il faut donc
     * l'oublier pour que le jeton suivant soit réellement réévalué. En
     * production chaque requête part d'une instance neuve.
     */
    private function usingToken(?string $token): static
    {
        $this->app['auth']->forgetGuards();

        return $token === null ? $this : $this->withHeader('Authorization', 'Bearer '.$token);
    }

    /**
     * Code lu dans le message réellement parti, e-mail par défaut.
     */
    private function sentOtpCode(): string
    {
        $mails = Mail::sent(OtpCode::class);

        $this->assertNotEmpty($mails, 'Aucun e-mail de code envoyé.');

        return $mails->last()->code;
    }

    private function sentOtpCodeBySms(): string
    {
        $this->assertNotEmpty($this->sms, 'Aucun SMS envoyé.');

        preg_match('/\b(\d{6})\b/', end($this->sms)['message'], $matches);

        $this->assertNotEmpty($matches, 'Aucun code à six chiffres dans le SMS.');

        return $matches[1];
    }

    private function employeeWithPassword(string $password = 'motdepasse'): User
    {
        return User::factory()
            ->employee($this->tenant()->getKey())
            ->create(['phone' => '0639112233', 'email' => 'said@karibu-dagoni.test', 'password_hash' => $password]);
    }

    public function test_connexion_par_mot_de_passe(): void
    {
        $user = $this->employeeWithPassword();

        $response = $this->postJson('/api/auth/login', [
            'email' => 'said@karibu-dagoni.test',
            'password' => 'motdepasse',
            'device_id' => 'pixel-de-said',
        ])->assertOk();

        $response->assertJsonPath('data.role', 'employee')
            ->assertJsonPath('data.tokens.token_type', 'Bearer')
            ->assertJsonStructure(['data' => ['user', 'permissions', 'tokens' => [
                'access_token', 'refresh_token', 'expires_in', 'refresh_expires_at',
            ]]]);

        // Le hash du mot de passe ne sort jamais.
        $this->assertArrayNotHasKey('password_hash', $response->json('data.user'));

        $this->assertNotNull($user->refresh()->last_login_at);

        // La session de l'appareil est enregistrée, le jeton n'y est que haché.
        $session = UserRefreshToken::query()->where('user_id', $user->getKey())->sole();
        $this->assertSame('pixel-de-said', $session->device_id);
        $this->assertSame(
            hash('sha256', $response->json('data.tokens.refresh_token')),
            $session->token_hash,
        );

        $this->assertDatabaseHas('audit_logs', ['action' => 'auth.login', 'actor_id' => $user->getKey()]);

        // Le numéro de téléphone n'est plus un identifiant de connexion :
        // sans adresse, la requête est rejetée d'emblée.
        $this->postJson('/api/auth/login', [
            'phone' => '0639112233', 'password' => 'motdepasse',
        ])->assertUnprocessable()->assertJsonValidationErrors(['email'], 'error.details');
    }

    public function test_le_jeton_ouvre_reellement_une_route_protegee(): void
    {
        $tenant = $this->tenant();
        $admin = User::factory()->forTenant($tenant->getKey(), Role::TENANT_ADMIN)
            ->create(['phone' => '0639445566', 'email' => 'admin@karibu-dagoni.test', 'password_hash' => 'motdepasse']);

        $token = $this->postJson('/api/auth/login', [
            'email' => 'admin@karibu-dagoni.test',
            'password' => 'motdepasse',
        ])->assertOk()->json('data.tokens.access_token');

        // Sans jeton : refusé.
        $this->getJson('/api/tenant/beneficiaries')
            ->assertUnauthorized()
            ->assertJsonPath('error.code', 'AUTHENTICATION_REQUIRED');

        // Avec le jeton : la requête aboutit et le tenant est celui du porteur.
        $this->usingToken($token)->postJson('/api/tenant/beneficiaries', [
            'last_name' => 'Ali', 'first_name' => 'Said',
        ])->assertCreated()->assertJsonPath('data.tenant_id', $tenant->getKey());

        $this->usingToken($token)->getJson('/api/auth/me')
            ->assertOk()
            ->assertJsonPath('data.user.id', $admin->getKey())
            ->assertJsonPath('data.tenant.id', $tenant->getKey());
    }

    public function test_un_jeton_falsifie_ou_expire_est_refuse(): void
    {
        config(['jwt.secret' => 'secret-de-test-suffisamment-long-pour-hs256']);

        $user = $this->employeeWithPassword();

        $valid = $this->postJson('/api/auth/login', ['email' => 'said@karibu-dagoni.test', 'password' => 'motdepasse'])
            ->assertOk()->json('data.tokens.access_token');

        $this->usingToken($valid)->getJson('/api/auth/me')->assertOk();

        // Signature altérée.
        $this->usingToken(substr($valid, 0, -2).'xy')->getJson('/api/auth/me')->assertUnauthorized();

        // Jeton expiré, signé avec la bonne clé.
        $expired = JWT::encode([
            'iss' => 'karibu-dagoni',
            'sub' => (string) $user->getKey(),
            'typ' => 'access',
            'iat' => now()->subHours(3)->getTimestamp(),
            'exp' => now()->subHours(2)->getTimestamp(),
        ], 'secret-de-test-suffisamment-long-pour-hs256', 'HS256');

        $this->usingToken($expired)->getJson('/api/auth/me')->assertUnauthorized();

        // Jeton d'un autre type que access.
        $wrongType = JWT::encode([
            'sub' => (string) $user->getKey(),
            'typ' => 'refresh',
            'exp' => now()->addHour()->getTimestamp(),
        ], 'secret-de-test-suffisamment-long-pour-hs256', 'HS256');

        $this->usingToken($wrongType)->getJson('/api/auth/me')->assertUnauthorized();
    }

    public function test_mauvais_mot_de_passe_et_compte_inconnu_donnent_la_meme_reponse(): void
    {
        $user = $this->employeeWithPassword();

        $this->postJson('/api/auth/login', ['email' => 'said@karibu-dagoni.test', 'password' => 'faux'])
            ->assertUnauthorized()
            ->assertJsonPath('error.code', 'INVALID_CREDENTIALS');

        $this->postJson('/api/auth/login', ['email' => 'inconnu@karibu-dagoni.test', 'password' => 'faux'])
            ->assertUnauthorized()
            ->assertJsonPath('error.code', 'INVALID_CREDENTIALS');

        $this->assertSame(
            2,
            AuditLog::query()->where('action', 'auth.login_failed')->count(),
        );
        $this->assertDatabaseHas('audit_logs', [
            'action' => 'auth.login_failed', 'actor_id' => $user->getKey(),
        ]);
    }

    public function test_un_compte_en_invitation_ou_desactive_ne_se_connecte_pas(): void
    {
        $tenant = $this->tenant();

        User::factory()->forTenant($tenant->getKey())->invitation()
            ->create(['phone' => '0639777001', 'email' => 'invite@karibu-dagoni.test', 'password_hash' => 'motdepasse']);

        $this->postJson('/api/auth/login', ['email' => 'invite@karibu-dagoni.test', 'password' => 'motdepasse'])
            ->assertForbidden()
            ->assertJsonPath('error.code', 'INVITATION_PENDING');

        User::factory()->forTenant($tenant->getKey())
            ->create(['phone' => '0639777002', 'email' => 'desactive@karibu-dagoni.test', 'password_hash' => 'motdepasse', 'status' => 'inactive']);

        $this->postJson('/api/auth/login', ['email' => 'desactive@karibu-dagoni.test', 'password' => 'motdepasse'])
            ->assertForbidden()
            ->assertJsonPath('error.code', 'ACCOUNT_DISABLED');
    }

    public function test_connexion_par_otp(): void
    {
        $user = $this->employeeWithPassword();

        $this->postJson('/api/auth/otp/request', ['phone' => '0639112233'])
            ->assertAccepted()
            ->assertJsonPath('data.expires_in', 300);

        $code = $this->sentOtpCode();

        // Mauvais code.
        $this->postJson('/api/auth/otp/verify', ['phone' => '0639112233', 'code' => '000000'])
            ->assertUnauthorized()
            ->assertJsonPath('error.code', 'INVALID_OTP');

        $tokens = $this->postJson('/api/auth/otp/verify', ['phone' => '0639112233', 'code' => $code])
            ->assertOk()
            ->assertJsonPath('data.user.id', $user->getKey())
            ->json('data.tokens');

        // Le jeton issu de l'OTP a la même forme et ouvre les mêmes routes.
        $this->usingToken($tokens['access_token'])->getJson('/api/auth/me')->assertOk();

        // Un code ne sert qu'une fois.
        $this->postJson('/api/auth/otp/verify', ['phone' => '0639112233', 'code' => $code])
            ->assertUnauthorized();

        $this->assertDatabaseHas('audit_logs', ['action' => 'auth.login_otp', 'actor_id' => $user->getKey()]);
    }

    public function test_une_demande_d_otp_sur_un_numero_inconnu_ne_revele_rien(): void
    {
        $known = $this->postJson('/api/auth/otp/request', ['phone' => '0639999999'])->assertAccepted();

        $user = $this->employeeWithPassword();

        $unknown = $this->postJson('/api/auth/otp/request', ['phone' => '0639112233'])->assertAccepted();

        $this->assertSame($known->json('data.message'), $unknown->json('data.message'));

        // Un seul message est parti, vers le compte réel : rien n'a été adressé
        // au numéro inconnu, et le canal emprunté ne transparaît pas non plus
        // dans la réponse.
        Mail::assertSentCount(1);
        Mail::assertSent(OtpCode::class, fn (OtpCode $mail) => $mail->hasTo((string) $user->email));
        $this->assertEmpty($this->sms);
    }

    public function test_finalisation_d_une_invitation(): void
    {
        $tenant = $this->tenant();
        $admin = $this->tenantAdmin($tenant);

        $invited = User::factory()->forTenant($tenant->getKey())->invitation()
            ->create(['phone' => '0639554433', 'email' => 'recrue@karibu-dagoni.test']);

        $code = $this->actingAs($admin)->postJson('/api/tenant/invitations', [
            'user_id' => $invited->getKey(),
        ])->assertCreated()->json('data.invitation_code');

        $this->assertNotEmpty($code);

        // Mauvais code refusé.
        $this->postJson('/api/auth/invitation/accept', [
            'phone' => '0639554433',
            'invitation_code' => 'MAUVAIS1',
            'mot_de_passe' => 'nouveaumotdepasse',
        ])->assertUnauthorized()->assertJsonPath('error.code', 'INVALID_INVITATION');

        $this->postJson('/api/auth/invitation/accept', [
            'phone' => '0639554433',
            'invitation_code' => $code,
            'mot_de_passe' => 'nouveaumotdepasse',
        ])->assertOk()->assertJsonPath('data.user.status', 'active');

        // Le compte est actif, son mot de passe fonctionne, et l'invitation est consommée.
        $this->postJson('/api/auth/login', [
            'email' => 'recrue@karibu-dagoni.test', 'password' => 'nouveaumotdepasse',
        ])->assertOk();

        $this->assertDatabaseCount('invitations', 0);
    }

    public function test_le_renouvellement_fait_tourner_le_jeton_de_rafraichissement(): void
    {
        $this->employeeWithPassword();

        $firstPair = $this->postJson('/api/auth/login', [
            'email' => 'said@karibu-dagoni.test', 'password' => 'motdepasse', 'device_id' => 'pixel',
        ])->assertOk()->json('data.tokens');

        $secondPair = $this->postJson('/api/auth/refresh', [
            'refresh_token' => $firstPair['refresh_token'],
            'device_id' => 'pixel',
        ])->assertOk()->json('data.tokens');

        $this->assertNotSame($firstPair['refresh_token'], $secondPair['refresh_token']);

        // L'ancien jeton ne sert plus.
        $this->postJson('/api/auth/refresh', ['refresh_token' => $firstPair['refresh_token']])
            ->assertUnauthorized()
            ->assertJsonPath('error.code', 'INVALID_REFRESH_TOKEN');

        // Le nouveau, si.
        $this->usingToken($secondPair['access_token'])->getJson('/api/auth/me')->assertOk();

        // Un seul jeton reste stocké pour cet appareil.
        $this->assertDatabaseCount('user_refresh_tokens', 1);
    }

    public function test_deconnexion_simple_et_globale(): void
    {
        $user = $this->employeeWithPassword();

        $mobile = $this->postJson('/api/auth/login', [
            'email' => 'said@karibu-dagoni.test', 'password' => 'motdepasse', 'device_id' => 'mobile',
        ])->json('data.tokens');

        $desk = $this->postJson('/api/auth/login', [
            'email' => 'said@karibu-dagoni.test', 'password' => 'motdepasse', 'device_id' => 'bureau',
        ])->json('data.tokens');

        $this->assertDatabaseCount('user_refresh_tokens', 2);

        $this->usingToken($mobile['access_token'])
            ->postJson('/api/auth/logout', ['refresh_token' => $mobile['refresh_token']])
            ->assertOk()
            ->assertJsonPath('data.revoked_sessions', 1);

        $this->assertDatabaseCount('user_refresh_tokens', 1);

        $this->usingToken($desk['access_token'])
            ->postJson('/api/auth/logout', ['tout' => true])
            ->assertOk();

        $this->assertDatabaseCount('user_refresh_tokens', 0);
        $this->assertDatabaseHas('audit_logs', ['action' => 'auth.logout', 'actor_id' => $user->getKey()]);
    }

    public function test_changement_de_mot_de_passe(): void
    {
        $user = $this->employeeWithPassword();

        $tokens = $this->postJson('/api/auth/login', [
            'email' => 'said@karibu-dagoni.test', 'password' => 'motdepasse',
        ])->json('data.tokens');

        // Le mot de passe actuel est exigé.
        $this->usingToken($tokens['access_token'])->postJson('/api/auth/change-password', [
            'mot_de_passe_actuel' => 'faux',
            'nouveau_mot_de_passe' => 'nouveaumotdepasse',
        ])->assertUnprocessable()->assertJsonPath('error.code', 'INVALID_CREDENTIALS');

        $this->usingToken($tokens['access_token'])->postJson('/api/auth/change-password', [
            'mot_de_passe_actuel' => 'motdepasse',
            'nouveau_mot_de_passe' => 'nouveaumotdepasse',
        ])->assertOk()->assertJsonStructure(['data' => ['tokens' => ['access_token']]]);

        // Les anciennes sessions sont révoquées, seule la nouvelle subsiste.
        $this->assertDatabaseCount('user_refresh_tokens', 1);
        $this->assertFalse($user->refresh()->password_reset_required);

        $this->postJson('/api/auth/login', ['email' => 'said@karibu-dagoni.test', 'password' => 'motdepasse'])
            ->assertUnauthorized();
        $this->postJson('/api/auth/login', ['email' => 'said@karibu-dagoni.test', 'password' => 'nouveaumotdepasse'])
            ->assertOk();

        $this->assertDatabaseHas('audit_logs', ['action' => 'auth.password_changed', 'actor_id' => $user->getKey()]);
    }

    public function test_mise_a_jour_de_son_profil(): void
    {
        $user = $this->employeeWithPassword();
        $email = (string) $user->email;

        $this->actingAs($user)->patchJson('/api/auth/profile', [
            'first_name' => 'Saïd',
            'fcm_token' => 'jeton-firebase',
        ])->assertOk()->assertJsonPath('data.first_name', 'Saïd');

        // L'adresse ne se change plus ici : refus explicite, pas champ ignoré.
        $this->actingAs($user)->patchJson('/api/auth/profile', [
            'email' => 'said@karibu-dagoni.test',
        ])
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'VALIDATION_FAILED')
            ->assertJsonValidationErrors(['email'], 'error.details');

        $this->assertSame($email, $user->refresh()->email);
    }

    public function test_le_debit_des_tentatives_de_connexion_est_limite(): void
    {
        $this->employeeWithPassword();

        for ($attempt = 0; $attempt < 10; $attempt++) {
            $this->postJson('/api/auth/login', ['email' => 'said@karibu-dagoni.test', 'password' => 'faux'])
                ->assertUnauthorized();
        }

        $this->postJson('/api/auth/login', ['email' => 'said@karibu-dagoni.test', 'password' => 'motdepasse'])
            ->assertStatus(429);
    }

    public function test_une_invitation_ne_reactive_pas_un_compte_desactive(): void
    {
        $tenant = $this->tenant();
        $admin = $this->tenantAdmin($tenant);

        $invited = User::factory()->employee($tenant->getKey())
            ->create(['phone' => '0639778899', 'status' => 'invited']);

        $code = $this->actingAs($admin)
            ->postJson('/api/tenant/invitations', ['user_id' => $invited->getKey()])
            ->assertCreated()
            ->json('data.invitation_code');

        // Le compte est fermé entre l'envoi de l'invitation et son usage.
        $invited->forceFill(['status' => 'inactive'])->save();

        $this->postJson('/api/auth/invitation/accept', [
            'phone' => '0639778899',
            'invitation_code' => $code,
            'mot_de_passe' => 'nouveau-mot-de-passe',
        ])
            ->assertForbidden()
            ->assertJsonPath('error.code', 'ACCOUNT_DISABLED');

        $this->assertSame('inactive', $invited->refresh()->status);

        // L'invitation n'est pas consommée : le compte pourra être finalisé
        // avec le même code une fois réactivé.
        $this->assertDatabaseHas('invitations', ['user_id' => $invited->getKey()]);
    }

    public function test_une_tentative_ratee_ne_repousse_pas_l_expiration_du_code(): void
    {
        $user = $this->employeeWithPassword();

        $this->postJson('/api/auth/otp/request', ['phone' => '0639112233'])->assertAccepted();

        $code = $this->sentOtpCode();

        // Une tentative ratée à quatre minutes réécrit l'entrée en cache.
        $this->travel(4)->minutes();

        $this->postJson('/api/auth/otp/verify', ['phone' => '0639112233', 'code' => '000000'])
            ->assertUnauthorized();

        // Deux minutes plus tard, le code a dépassé ses cinq minutes de validité.
        $this->travel(2)->minutes();

        $this->postJson('/api/auth/otp/verify', ['phone' => '0639112233', 'code' => $code])
            ->assertUnauthorized()
            ->assertJsonPath('error.code', 'INVALID_OTP');

        $this->travelBack();

        $this->assertDatabaseMissing('audit_logs', [
            'action' => 'auth.login_otp',
            'actor_id' => $user->getKey(),
        ]);
    }

    public function test_le_code_part_par_email_et_le_compte_se_designe_par_son_adresse(): void
    {
        $user = User::factory()->employee($this->tenant()->getKey())
            ->create(['phone' => '0639221100', 'email' => 'said.ali@karibu-dagoni.test']);

        $this->postJson('/api/auth/otp/request', ['identifiant' => 'said.ali@karibu-dagoni.test'])
            ->assertAccepted();

        Mail::assertSent(OtpCode::class, fn (OtpCode $mail) => $mail->hasTo('said.ali@karibu-dagoni.test'));

        // L'e-mail est prioritaire : le SMS n'est pas sollicité.
        $this->assertEmpty($this->sms);

        $this->postJson('/api/auth/otp/verify', [
            'identifiant' => 'said.ali@karibu-dagoni.test',
            'code' => $this->sentOtpCode(),
        ])
            ->assertOk()
            ->assertJsonPath('data.user.id', $user->getKey());
    }

    public function test_le_code_demande_par_adresse_se_verifie_avec_le_numero(): void
    {
        User::factory()->employee($this->tenant()->getKey())
            ->create(['phone' => '0639221101', 'email' => 'ali.said@karibu-dagoni.test']);

        // L'entrée de cache est indexée sur le compte, pas sur l'identifiant
        // employé pour la demande : les deux portes mènent au même code.
        $this->postJson('/api/auth/otp/request', ['identifiant' => 'ali.said@karibu-dagoni.test'])
            ->assertAccepted();

        $this->postJson('/api/auth/otp/verify', [
            'phone' => '0639221101',
            'code' => $this->sentOtpCode(),
        ])->assertOk();
    }

    public function test_le_sms_prend_le_relais_quand_l_adresse_n_est_pas_routable(): void
    {
        // Le repli SMS n'appartient qu'au mode « stub » : le canal de base est
        // désormais l'e-mail, il faut donc le régler explicitement.
        PlatformSetting::query()->updateOrCreate(
            ['key' => PlatformSetting::KEY],
            ['otp_mode' => 'stub'],
        );

        $user = User::factory()->employee($this->tenant()->getKey())
            ->create(['phone' => '0639221102', 'email' => 'sans-adresse-0639221102@karibu-dagoni.invalid']);

        $this->postJson('/api/auth/otp/request', ['phone' => '0639221102'])->assertAccepted();

        Mail::assertNothingSent();

        $this->postJson('/api/auth/otp/verify', [
            'phone' => '0639221102',
            'code' => $this->sentOtpCodeBySms(),
        ])
            ->assertOk()
            ->assertJsonPath('data.user.id', $user->getKey());
    }

    public function test_une_demande_sans_identifiant_est_refusee(): void
    {
        $this->postJson('/api/auth/otp/request', [])
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'VALIDATION_FAILED');
    }
}

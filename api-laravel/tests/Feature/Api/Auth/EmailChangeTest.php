<?php

namespace Tests\Feature\Api\Auth;

use App\Mail\EmailChangeAlert;
use App\Mail\EmailChangeCode;
use App\Models\User;
use Illuminate\Support\Facades\Mail;
use Tests\Feature\Api\ApiTestCase;

/**
 * Changement d'adresse e-mail avec confirmation.
 *
 * L'adresse porte les codes de connexion : tant qu'elle n'est pas prouvée, elle
 * ne doit pas remplacer l'ancienne — sans quoi une faute de frappe coupe le
 * compte de son canal, ou le cède au titulaire de l'adresse mal saisie.
 */
class EmailChangeTest extends ApiTestCase
{
    protected function setUp(): void
    {
        parent::setUp();

        Mail::fake();
    }

    public function test_l_ancienne_adresse_reste_active_tant_que_la_nouvelle_n_est_pas_confirmee(): void
    {
        $user = $this->account('said@karibu-dagoni.test');

        $this->actingAs($user)->postJson('/api/auth/email', ['email' => 'nouvelle@karibu-dagoni.test'])
            ->assertAccepted()
            ->assertJsonPath('data.pending_email', 'nouvelle@karibu-dagoni.test');

        // Rien n'a bougé sur le compte.
        $this->assertSame('said@karibu-dagoni.test', $user->refresh()->email);

        // Le code part vers la nouvelle adresse, et vers elle seule.
        Mail::assertSent(
            EmailChangeCode::class,
            fn (EmailChangeCode $m) => $m->hasTo('nouvelle@karibu-dagoni.test'),
        );

        // L'ancienne est avertie : c'est le seul endroit où son titulaire peut
        // apprendre qu'on tente de la remplacer.
        Mail::assertSent(
            EmailChangeAlert::class,
            fn (EmailChangeAlert $m) => $m->hasTo('said@karibu-dagoni.test'),
        );

        // La demande est visible sur le compte.
        $this->actingAs($user)->getJson('/api/auth/me')
            ->assertOk()
            ->assertJsonPath('data.pending_email', 'nouvelle@karibu-dagoni.test');

        $this->actingAs($user)->postJson('/api/auth/email/confirm', ['code' => $this->sentCode()])
            ->assertOk()
            ->assertJsonPath('data.email', 'nouvelle@karibu-dagoni.test');

        $this->assertSame('nouvelle@karibu-dagoni.test', $user->refresh()->email);
        $this->assertDatabaseCount('email_change_requests', 0);
    }

    public function test_un_code_errone_ne_change_rien_et_finit_par_griller_la_demande(): void
    {
        $user = $this->account('said@karibu-dagoni.test');

        $this->actingAs($user)->postJson('/api/auth/email', ['email' => 'nouvelle@karibu-dagoni.test'])
            ->assertAccepted();

        $real = $this->sentCode();

        for ($i = 0; $i < (int) config('api.changement_email.tentatives_max'); $i++) {
            $this->actingAs($user)->postJson('/api/auth/email/confirm', ['code' => '000000'])
                ->assertUnauthorized()
                ->assertJsonPath('error.code', 'INVALID_CODE');
        }

        // La tentative qui dépasse le plafond détruit la demande, sans dire
        // pourquoi : le vrai code présenté à ce moment-là ne vaut déjà plus rien.
        $this->actingAs($user)->postJson('/api/auth/email/confirm', ['code' => $real])
            ->assertUnauthorized()
            ->assertJsonPath('error.code', 'INVALID_CODE');

        // Et il n'y a plus rien à confirmer ensuite.
        $this->actingAs($user)->postJson('/api/auth/email/confirm', ['code' => $real])
            ->assertNotFound()
            ->assertJsonPath('error.code', 'NO_PENDING_REQUEST');

        $this->assertDatabaseCount('email_change_requests', 0);

        $this->assertSame('said@karibu-dagoni.test', $user->refresh()->email);
    }

    public function test_une_demande_expiree_ne_confirme_plus(): void
    {
        $user = $this->account('said@karibu-dagoni.test');

        $this->actingAs($user)->postJson('/api/auth/email', ['email' => 'nouvelle@karibu-dagoni.test'])
            ->assertAccepted();

        $code = $this->sentCode();

        $this->travel((int) config('api.changement_email.ttl_minutes') + 1)->minutes();

        $this->actingAs($user)->postJson('/api/auth/email/confirm', ['code' => $code])
            ->assertNotFound()
            ->assertJsonPath('error.code', 'NO_PENDING_REQUEST');

        $this->travelBack();

        $this->assertSame('said@karibu-dagoni.test', $user->refresh()->email);
    }

    public function test_une_adresse_prise_entre_temps_est_refusee_a_la_confirmation(): void
    {
        $user = $this->account('said@karibu-dagoni.test');

        $this->actingAs($user)->postJson('/api/auth/email', ['email' => 'convoitee@karibu-dagoni.test'])
            ->assertAccepted();

        $code = $this->sentCode();

        // Un autre compte prend l'adresse pendant la confirmation.
        $this->account('convoitee@karibu-dagoni.test');

        $this->actingAs($user)->postJson('/api/auth/email/confirm', ['code' => $code])
            ->assertStatus(409)
            ->assertJsonPath('error.code', 'EMAIL_UNAVAILABLE');

        $this->assertSame('said@karibu-dagoni.test', $user->refresh()->email);
    }

    public function test_une_adresse_deja_prise_est_refusee_des_la_demande(): void
    {
        $this->account('occupee@karibu-dagoni.test');
        $user = $this->account('said@karibu-dagoni.test');

        $this->actingAs($user)->postJson('/api/auth/email', ['email' => 'occupee@karibu-dagoni.test'])
            ->assertUnprocessable()
            ->assertJsonValidationErrors(['email'], 'error.details');

        Mail::assertNothingSent();
    }

    public function test_la_demande_peut_etre_annulee(): void
    {
        $user = $this->account('said@karibu-dagoni.test');

        $this->actingAs($user)->postJson('/api/auth/email', ['email' => 'nouvelle@karibu-dagoni.test'])
            ->assertAccepted();

        $code = $this->sentCode();

        $this->actingAs($user)->deleteJson('/api/auth/email')->assertNoContent();

        $this->actingAs($user)->postJson('/api/auth/email/confirm', ['code' => $code])
            ->assertNotFound()
            ->assertJsonPath('error.code', 'NO_PENDING_REQUEST');

        $this->actingAs($user)->getJson('/api/auth/me')
            ->assertOk()
            ->assertJsonPath('data.pending_email', null);
    }

    public function test_une_nouvelle_demande_remplace_la_precedente(): void
    {
        $user = $this->account('said@karibu-dagoni.test');

        $this->actingAs($user)->postJson('/api/auth/email', ['email' => 'premiere@karibu-dagoni.test'])
            ->assertAccepted();

        $firstCode = $this->sentCode();

        $this->actingAs($user)->postJson('/api/auth/email', ['email' => 'seconde@karibu-dagoni.test'])
            ->assertAccepted()
            ->assertJsonPath('data.pending_email', 'seconde@karibu-dagoni.test');

        // Une seule demande par compte : la seconde a remplacé la première.
        $this->assertDatabaseCount('email_change_requests', 1);

        $this->actingAs($user)->postJson('/api/auth/email/confirm', ['code' => $firstCode])
            ->assertUnauthorized();

        $this->actingAs($user)->postJson('/api/auth/email/confirm', ['code' => $this->sentCode()])
            ->assertOk();

        $this->assertSame('seconde@karibu-dagoni.test', $user->refresh()->email);
        $this->assertDatabaseCount('email_change_requests', 0);
    }

    private function account(string $email): User
    {
        return User::factory()->employee($this->tenant()->getKey())->create(['email' => $email]);
    }

    private function sentCode(): string
    {
        $sent = Mail::sent(EmailChangeCode::class);

        $this->assertNotEmpty($sent, 'Aucun code de confirmation envoyé.');

        return $sent->last()->code;
    }
}

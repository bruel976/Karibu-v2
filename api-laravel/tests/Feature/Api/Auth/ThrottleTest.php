<?php

namespace Tests\Feature\Api\Auth;

use Tests\Feature\Api\ApiTestCase;

/**
 * Chaque route d'authentification a sa propre limite de débit : les
 * connexions d'un même poste ne doivent pas consommer le quota des demandes
 * de code, et le refus s'énonce en français.
 */
class ThrottleTest extends ApiTestCase
{
    public function test_les_connexions_ne_consomment_pas_le_quota_des_demandes_de_code(): void
    {
        for ($i = 0; $i < 5; $i++) {
            $this->postJson('/api/auth/login', ['email' => 'inconnu@karibu-dagoni.test', 'password' => 'x'])
                ->assertStatus(401);
        }

        $this->postJson('/api/auth/otp/request', ['identifiant' => 'inconnu@karibu-dagoni.test'])
            ->assertAccepted();
    }

    public function test_le_depassement_de_la_limite_est_refuse_en_francais(): void
    {
        for ($i = 0; $i < 5; $i++) {
            $this->postJson('/api/auth/otp/request', ['identifiant' => 'inconnu@karibu-dagoni.test'])
                ->assertAccepted();
        }

        $this->postJson('/api/auth/otp/request', ['identifiant' => 'inconnu@karibu-dagoni.test'])
            ->assertStatus(429)
            ->assertJsonPath('error.code', 'TOO_MANY_REQUESTS')
            ->assertJsonPath('error.message', 'Trop de requêtes, réessayez dans un instant.');
    }
}

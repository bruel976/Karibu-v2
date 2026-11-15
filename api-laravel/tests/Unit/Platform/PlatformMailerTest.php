<?php

namespace Tests\Unit\Platform;

use App\Services\Platform\PlatformMailer;
use Tests\TestCase;

/**
 * Traduction des réglages en configuration de transport. Ce test ne touche ni
 * la base ni le réseau : il ne juge que la configuration produite.
 */
class PlatformMailerTest extends TestCase
{
    private function settings(array $overrides = []): array
    {
        return array_merge([
            'smtp_host' => '',
            'smtp_port' => 587,
            'smtp_secure' => false,
            'smtp_user' => '',
            'smtp_password' => '',
            'smtp_from' => 'Karibu Dagoni <noreply@karibu-mayotte.fr>',
        ], $overrides);
    }

    public function test_sans_hote_en_base_le_mailer_par_defaut_est_conserve(): void
    {
        config(['mail.default' => 'log']);

        $mailer = new PlatformMailer;

        $this->assertSame('log', $mailer->configure($this->settings()));
        $this->assertNull(config('mail.mailers.'.PlatformMailer::MAILER));
    }

    public function test_l_hote_en_base_prime_sur_l_environnement(): void
    {
        config(['mail.default' => 'log', 'mail.mailers.smtp.host' => 'depuis-env.example']);

        $mailer = new PlatformMailer;

        $this->assertSame(PlatformMailer::MAILER, $mailer->configure($this->settings([
            'smtp_host' => 'smtp.example.yt',
            'smtp_port' => 2525,
            'smtp_user' => 'envoi@example.yt',
            'smtp_password' => 'secret',
        ])));

        $config = config('mail.mailers.'.PlatformMailer::MAILER);

        $this->assertSame('smtp', $config['transport']);
        $this->assertSame('smtp.example.yt', $config['host']);
        $this->assertSame(2525, $config['port']);
        $this->assertSame('envoi@example.yt', $config['username']);
        $this->assertSame('secret', $config['password']);
    }

    public function test_l_absence_d_utilisateur_laisse_le_transport_sans_authentification(): void
    {
        $config = $this->configFor($this->settings(['smtp_host' => 'smtp.example.yt']));

        $this->assertNull($config['username']);
        $this->assertNull($config['password']);
    }

    public function test_le_chiffrement_suit_le_reglage(): void
    {
        $clair = $this->configFor($this->settings(['smtp_host' => 'a.example', 'smtp_secure' => false]));
        $chiffre = $this->configFor($this->settings(['smtp_host' => 'a.example', 'smtp_secure' => true]));

        $this->assertSame('smtp', $clair['scheme']);
        $this->assertNull($clair['encryption']);
        $this->assertSame('smtps', $chiffre['scheme']);
        $this->assertSame('tls', $chiffre['encryption']);
    }

    public function test_l_expediteur_est_decoupe_en_nom_et_adresse(): void
    {
        $config = $this->configFor($this->settings([
            'smtp_host' => 'a.example',
            'smtp_from' => 'Karibu Dagoni <noreply@karibu-mayotte.fr>',
        ]));

        $this->assertSame('noreply@karibu-mayotte.fr', $config['from']['address']);
        $this->assertSame('Karibu Dagoni', $config['from']['name']);
    }

    public function test_un_expediteur_reduit_a_une_adresse_est_accepte(): void
    {
        $config = $this->configFor($this->settings([
            'smtp_host' => 'a.example',
            'smtp_from' => 'noreply@karibu-mayotte.fr',
        ]));

        $this->assertSame('noreply@karibu-mayotte.fr', $config['from']['address']);
        $this->assertNull($config['from']['name']);
    }

    public function test_un_transport_qui_n_atteint_personne_ne_vaut_pas_configuration(): void
    {
        $mailer = new PlatformMailer;

        config(['mail.default' => 'log', 'mail.mailers.log.transport' => 'log']);
        $this->assertFalse($mailer->canSend($this->settings()));

        config(['mail.default' => 'array', 'mail.mailers.array.transport' => 'array']);
        $this->assertFalse($mailer->canSend($this->settings()));

        // Un compte en base suffit, quel que soit le mailer par défaut.
        $this->assertTrue($mailer->canSend($this->settings(['smtp_host' => 'smtp.example.yt'])));

        // Un SMTP venu de l'environnement suffit aussi.
        config(['mail.default' => 'smtp', 'mail.mailers.smtp.transport' => 'smtp']);
        $this->assertTrue($mailer->canSend($this->settings()));
    }

    private function configFor(array $settings): array
    {
        (new PlatformMailer)->configure($settings);

        return config('mail.mailers.'.PlatformMailer::MAILER);
    }
}

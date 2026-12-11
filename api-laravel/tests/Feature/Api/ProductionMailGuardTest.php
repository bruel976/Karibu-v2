<?php

namespace Tests\Feature\Api;

use App\Models\PlatformSetting;
use App\Services\Platform\ProductionMailGuard;
use RuntimeException;

/**
 * Une production sans transport e-mail réel ne doit pas démarrer : les codes
 * OTP partiraient dans les journaux et plus personne ne pourrait se connecter.
 */
class ProductionMailGuardTest extends ApiTestCase
{
    public function test_une_production_sans_transport_reel_est_refusee(): void
    {
        config(['mail.default' => 'log', 'mail.from.address' => 'no-reply@karibu-dagoni.yt']);

        $this->expectException(RuntimeException::class);
        $this->expectExceptionMessage('aucun transport');

        app(ProductionMailGuard::class)->assertConfigured(true);
    }

    public function test_hors_production_la_garde_ne_refuse_jamais(): void
    {
        config(['mail.default' => 'log', 'mail.from.address' => 'hello@example.com']);

        app(ProductionMailGuard::class)->assertConfigured(false);

        $this->addToAssertionCount(1);
    }

    public function test_un_smtp_en_base_autorise_le_demarrage_malgre_un_mailer_log(): void
    {
        config(['mail.default' => 'log', 'mail.from.address' => 'no-reply@karibu-dagoni.yt']);
        PlatformSetting::query()->create(['key' => PlatformSetting::KEY, 'smtp_host' => 'smtp.example.yt']);

        app(ProductionMailGuard::class)->assertConfigured(true);

        $this->addToAssertionCount(1);
    }

    public function test_un_expediteur_factice_est_refuse_en_production(): void
    {
        config(['mail.default' => 'smtp', 'mail.from.address' => 'hello@example.com']);

        $this->expectException(RuntimeException::class);
        $this->expectExceptionMessage('expéditeur');

        app(ProductionMailGuard::class)->assertConfigured(true);
    }

    public function test_le_defaut_d_expediteur_est_l_adresse_karibu(): void
    {
        $this->assertSame('no-reply@karibu-dagoni.yt', config('mail.from.address'));
    }
}

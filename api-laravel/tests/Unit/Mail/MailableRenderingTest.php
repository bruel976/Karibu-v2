<?php

namespace Tests\Unit\Mail;

use App\Mail\EmailChangeAlert;
use App\Mail\EmailChangeCode;
use App\Mail\OtpCode;
use App\Mail\TestEmail;
use Tests\TestCase;

/**
 * Rendu effectif des messages.
 *
 * Mail::fake() n'assemble pas les gabarits : un message dont la vue attend une
 * variable qui n'existe plus passe toute la suite au vert et n'échoue qu'en
 * production, au moment d'envoyer un code de connexion. Ces cas rendent donc
 * réellement chaque message.
 */
class MailableRenderingTest extends TestCase
{
    public function test_le_code_de_connexion_est_rendu_avec_ses_variables(): void
    {
        $rendu = (new OtpCode('123456', 5, 'Anrifia'))->render();

        $this->assertStringContainsString('Anrifia', $rendu);
        $this->assertStringContainsString('123456', $rendu);
        $this->assertStringContainsString('5 minutes', $rendu);
    }

    public function test_le_code_de_changement_d_adresse_est_rendu(): void
    {
        $rendu = (new EmailChangeCode('654321', 30, 'Anrifia'))->render();

        $this->assertStringContainsString('654321', $rendu);
        $this->assertStringContainsString('30 minutes', $rendu);
    }

    public function test_l_avertissement_de_changement_d_adresse_est_rendu(): void
    {
        $rendu = (new EmailChangeAlert('nouvelle@example.yt', 'Anrifia'))->render();

        $this->assertStringContainsString('nouvelle@example.yt', $rendu);
    }

    public function test_le_message_de_test_rappelle_l_expediteur(): void
    {
        $rendu = (new TestEmail('Karibu <no-reply@example.yt>'))->render();

        $this->assertStringContainsString('no-reply@example.yt', $rendu);
    }
}

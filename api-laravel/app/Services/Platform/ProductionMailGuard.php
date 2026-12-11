<?php

namespace App\Services\Platform;

use Illuminate\Support\Facades\Schema;
use RuntimeException;
use Throwable;

/**
 * Garde de démarrage pour la production : une installation qui ne peut
 * joindre personne par e-mail ne doit pas démarrer en silence.
 *
 * Les codes de connexion (OTP) partent par e-mail : avec le transport « log »
 * de l'exemple et aucun SMTP enregistré en base, ils seraient écrits dans un
 * fichier de journaux et plus personne ne pourrait se connecter. Le refus est
 * donc au démarrage, là où l'exploitant le verra, plutôt qu'à la première
 * demande de code.
 *
 * L'environnement de production est passé en paramètre pour rester testable :
 * les tests tournent en « testing » avec le transport « array ».
 *
 * Cas écartés volontairement :
 * - base pas encore migrée (table absente) : `php artisan migrate` doit
 *   pouvoir tourner sur une installation neuve ;
 * - base injoignable : l'erreur de connexion suffit à diagnostiquer, elle ne
 *   doit pas être masquée par un message sur les e-mails.
 */
class ProductionMailGuard
{
    public function __construct(
        private readonly PlatformSettingsService $settings,
        private readonly PlatformMailer $mailer,
    ) {}

    public function assertConfigured(bool $production): void
    {
        if (! $production) {
            return;
        }

        $problems = [];

        $from = (string) config('mail.from.address', '');

        if ($from === '' || str_contains($from, 'example.')) {
            $problems[] = 'expéditeur par défaut factice (MAIL_FROM_ADDRESS)';
        }

        $settings = $this->databaseSettings();

        if ($settings !== null && ! $this->mailer->canSend($settings)) {
            $problems[] = 'aucun transport e-mail réel (MAIL_MAILER=log/array et aucun SMTP enregistré)';
        }

        if ($problems !== []) {
            throw new RuntimeException(
                'Configuration e-mail de production incomplète : '.implode(' ; ', $problems).'. '
                .'Renseignez MAIL_MAILER=smtp, MAIL_HOST, MAIL_FROM_ADDRESS dans l\'environnement, '
                .'ou le compte SMTP depuis /plateforme (voir le README, « Checklist de mise en production »).'
            );
        }
    }

    /**
     * @return array<string, mixed>|null null quand les réglages ne sont pas lisibles (pas encore migré, base injoignable)
     */
    private function databaseSettings(): ?array
    {
        try {
            if (! Schema::hasTable('platform_settings')) {
                return null;
            }

            return $this->settings->current();
        } catch (Throwable) {
            return null;
        }
    }
}

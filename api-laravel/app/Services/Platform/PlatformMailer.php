<?php

namespace App\Services\Platform;

use Illuminate\Mail\Mailable;
use Illuminate\Mail\SentMessage;
use Illuminate\Support\Facades\Mail;

/**
 * Émission des e-mails de la plateforme avec le compte d'envoi configuré en
 * base.
 *
 * Sans cette pièce, l'écran de réglages SMTP serait décoratif : Laravel lirait
 * toujours les variables d'environnement et le super_admin modifierait des
 * champs sans effet. Le compte enregistré en base prime donc, et
 * l'environnement sert de repli quand aucun hôte n'est renseigné.
 *
 * Le mailer est déclaré sous le nom « platform » au moment de l'envoi plutôt
 * qu'en écrasant mail.default : la configuration du projet reste lisible, et
 * une requête qui n'envoie rien ne voit pas ses réglages modifiés.
 */
class PlatformMailer
{
    public const MAILER = 'platform';

    /** Transports qui n'atteignent personne : ils ne prouvent aucune config. */
    private const DEAD_ENDS = ['log', 'array'];

    /**
     * @param  array<string, mixed>  $settings
     * @return string|null l'identifiant du message, si le transport en donne un
     */
    public function send(string $to, Mailable $mailable, array $settings): ?string
    {
        $sent = Mail::mailer($this->configure($settings))->to($to)->send($mailable);

        return $sent instanceof SentMessage ? $sent->getMessageId() : null;
    }

    /**
     * Vrai si un compte d'envoi est joignable, en base ou par l'environnement.
     *
     * @param  array<string, mixed>  $settings
     */
    public function canSend(array $settings): bool
    {
        if ($this->hasDatabaseAccount($settings)) {
            return true;
        }

        $default = (string) config('mail.default');

        return ! in_array((string) config("mail.mailers.{$default}.transport"), self::DEAD_ENDS, true);
    }

    /**
     * Nom du mailer qui sera employé, pour le dire à l'appelant.
     *
     * @param  array<string, mixed>  $settings
     */
    public function transportName(array $settings): string
    {
        return $this->hasDatabaseAccount($settings) ? self::MAILER : (string) config('mail.default');
    }

    /**
     * Déclare le mailer « platform » à partir des réglages et renvoie son nom,
     * ou celui du mailer par défaut si aucun hôte n'est enregistré.
     *
     * @param  array<string, mixed>  $settings
     */
    public function configure(array $settings): string
    {
        if (! $this->hasDatabaseAccount($settings)) {
            return (string) config('mail.default');
        }

        $secure = (bool) $settings['smtp_secure'];
        $user = (string) $settings['smtp_user'];

        config([
            'mail.mailers.'.self::MAILER => [
                'transport' => 'smtp',
                // scheme est la clé lue par Laravel ; encryption est conservée
                // pour les transports qui la consultent encore.
                'scheme' => $secure ? 'smtps' : 'smtp',
                'encryption' => $secure ? 'tls' : null,
                'host' => (string) $settings['smtp_host'],
                'port' => (int) $settings['smtp_port'],
                'username' => $user !== '' ? $user : null,
                'password' => $user !== '' ? (string) $settings['smtp_password'] : null,
                'timeout' => null,
                'from' => $this->parseFrom((string) $settings['smtp_from']),
            ],
        ]);

        return self::MAILER;
    }

    /**
     * @param  array<string, mixed>  $settings
     */
    private function hasDatabaseAccount(array $settings): bool
    {
        return ($settings['smtp_host'] ?? '') !== '';
    }

    /**
     * Découpe « Karibu Dagoni <noreply@exemple.yt> » en adresse et nom, la
     * forme attendue par la configuration de Laravel. Une valeur qui n'est
     * qu'une adresse est acceptée telle quelle.
     *
     * @return array{address: string, name: string|null}
     */
    private function parseFrom(string $from): array
    {
        if (preg_match('/^\s*(.*?)\s*<\s*(.+?)\s*>\s*$/', $from, $matches) === 1) {
            $name = trim($matches[1], " \t\"");

            return ['address' => $matches[2], 'name' => $name !== '' ? $name : null];
        }

        return ['address' => trim($from), 'name' => null];
    }
}

<?php

namespace App\Services\Auth;

use App\Contracts\SmsSender;
use App\Mail\OtpCode;
use App\Models\User;
use App\Services\Platform\PlatformMailer;
use App\Services\Platform\PlatformSettingsService;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Date;

/**
 * Codes à usage unique.
 *
 * Le schéma de base ne prévoit pas de table pour ces codes : ils vivent dans le
 * cache, hachés, le temps de leur validité, ce qui donne l'expiration
 * automatique sans travail de purge.
 *
 * L'e-mail est le canal principal ; le SMS ne sert qu'aux comptes dont
 * l'adresse n'est pas routable. L'entrée de cache est indexée sur
 * l'identifiant du compte et non sur son téléphone, pour que le code demandé
 * avec une adresse et vérifié avec un numéro — ou l'inverse — reste le même.
 */
class OtpService
{
    public const CANAL_EMAIL = 'email';

    public const CANAL_SMS = 'sms';

    public const CANAL_AUCUN = 'aucun';

    public function __construct(
        private readonly SmsSender $sms,
        private readonly PlatformMailer $mailer,
        private readonly PlatformSettingsService $settings,
    ) {}

    /**
     * Génère un code, le stocke haché et l'achemine.
     *
     * @return string le canal réellement emprunté
     */
    public function send(User $user): string
    {
        $code = $this->generateCode();
        $expiresAt = now()->addMinutes($this->ttl());

        Cache::put(
            $this->key($user),
            [
                'hash' => hash('sha256', $code),
                'attempts' => 0,
                // L'échéance est mémorisée avec le code : une tentative ratée
                // réécrit l'entrée, elle ne doit pas en repousser l'expiration.
                'expires_at' => $expiresAt->getTimestamp(),
            ],
            $expiresAt,
        );

        return $this->deliver($user, $code);
    }

    /**
     * Vérifie un code et le consomme. Un code ne sert qu'une fois, et le nombre
     * de tentatives est plafonné pour empêcher le balayage des combinaisons.
     */
    public function verify(User $user, string $code): bool
    {
        $key = $this->key($user);

        /** @var array{hash: string, tentatives: int, expires_at: int}|null $entry */
        $entry = Cache::get($key);

        if ($entry === null) {
            return false;
        }

        if ($entry['attempts'] >= $this->maxAttempts()) {
            Cache::forget($key);

            return false;
        }

        if (! hash_equals($entry['hash'], hash('sha256', $code))) {
            $expiresAt = $entry['expires_at'];

            Cache::put(
                $key,
                [
                    'hash' => $entry['hash'],
                    'attempts' => $entry['attempts'] + 1,
                    'expires_at' => $expiresAt,
                ],
                Date::createFromTimestamp($expiresAt),
            );

            return false;
        }

        Cache::forget($key);

        return true;
    }

    public function invalidate(User $user): void
    {
        Cache::forget($this->key($user));
    }

    /**
     * Choix du canal, dicté par le mode d'acheminement des réglages de la
     * plateforme :
     *
     * - « email »  : e-mail seulement. Un compte dont l'adresse n'est pas
     *                routable n'est pas joignable, et on le dit.
     * - « twilio » : SMS seulement.
     * - « stub »   : automatique — e-mail si l'adresse est routable, SMS sinon.
     *
     * Contrairement au mode « stub » de l'implémentation Express, celui-ci
     * n'accepte pas n'importe quel code : les codes sont toujours tirés au sort
     * et vérifiés. Le mode ne décide que de la route empruntée, il n'affaiblit
     * jamais la vérification.
     */
    private function deliver(User $user, string $code): string
    {
        $settings = $this->settings->current();
        $mode = (string) $settings['otp_mode'];

        if ($mode === 'twilio') {
            return $this->deliverBySms($user, $code);
        }

        if ($user->emailIsReachable()) {
            $this->mailer->send(
                (string) $user->email,
                new OtpCode($code, $this->ttl(), (string) $user->first_name),
                $settings,
            );

            return self::CANAL_EMAIL;
        }

        if ($mode === 'email' || ! config('api.otp.repli_sms')) {
            return self::CANAL_AUCUN;
        }

        return $this->deliverBySms($user, $code);
    }

    private function deliverBySms(User $user, string $code): string
    {
        $this->sms->send(
            (string) $user->phone,
            "Karibu Dagoni : votre code de connexion est {$code}. Il expire dans {$this->ttl()} minutes.",
        );

        return self::CANAL_SMS;
    }

    private function generateCode(): string
    {
        $length = max(4, (int) config('jwt.otp.longueur'));

        $code = '';

        for ($i = 0; $i < $length; $i++) {
            $code .= random_int(0, 9);
        }

        return $code;
    }

    private function key(User $user): string
    {
        return 'karibu.otp.'.$user->getKey();
    }

    private function ttl(): int
    {
        return max(1, (int) config('jwt.otp.ttl_minutes'));
    }

    private function maxAttempts(): int
    {
        return max(1, (int) config('jwt.otp.tentatives_max'));
    }
}

<?php

namespace App\Services\Auth;

use App\Mail\EmailChangeAlert;
use App\Mail\EmailChangeCode;
use App\Models\EmailChangeRequest;
use App\Models\User;
use App\Services\Platform\PlatformMailer;
use App\Services\Platform\PlatformSettingsService;
use Illuminate\Support\Facades\DB;

/**
 * Changement d'adresse e-mail avec confirmation.
 *
 * L'adresse porte les codes de connexion : elle n'est écrite qu'une fois prouvé
 * que son titulaire y a accès. Le code part vers la nouvelle adresse et vers
 * elle seule ; l'ancienne reçoit un avertissement, parce qu'elle est le seul
 * endroit où son propriétaire peut apprendre qu'on tente de la remplacer.
 *
 * Ce code est délibérément distinct de celui de connexion : réutiliser l'OTP
 * reviendrait à envoyer un sésame de session à une adresse non encore vérifiée,
 * c'est-à-dire à rouvrir la prise de contrôle que ce cycle referme.
 */
class EmailChangeService
{
    public function __construct(
        private readonly PlatformMailer $mailer,
        private readonly PlatformSettingsService $settings,
    ) {}

    /**
     * Ouvre une demande, en remplaçant celle qui serait en cours.
     */
    public function request(User $user, string $newEmail): EmailChangeRequest
    {
        $code = $this->generateCode();
        $previous = (string) $user->email;

        $requested = EmailChangeRequest::query()->updateOrCreate(
            ['user_id' => $user->getKey()],
            [
                'email' => $newEmail,
                'code_hash' => hash('sha256', $code),
                'attempts' => 0,
                'expires_at' => now()->addMinutes($this->ttl()),
            ],
        );

        $settings = $this->settings->current();

        $this->mailer->send(
            $newEmail,
            new EmailChangeCode($code, $this->ttl(), (string) $user->first_name),
            $settings,
        );

        // L'ancienne adresse n'est prévenue que si elle est réellement joignable.
        if ($user->emailIsReachable() && $previous !== $newEmail) {
            $this->mailer->send(
                $previous,
                new EmailChangeAlert($newEmail, (string) $user->first_name),
                $settings,
            );
        }

        return $requested;
    }

    /**
     * Confirme la demande en cours. Renvoie le motif de refus, ou null en cas
     * de succès.
     */
    public function confirm(User $user, string $code): ?string
    {
        $requested = $this->pendingRequest($user);

        if ($requested === null) {
            return 'NO_PENDING_REQUEST';
        }

        if ($requested->attempts >= $this->maxAttempts()) {
            $requested->delete();

            return 'INVALID_CODE';
        }

        if (! hash_equals((string) $requested->code_hash, hash('sha256', $code))) {
            $requested->increment('attempts');

            return 'INVALID_CODE';
        }

        // L'unicité est revérifiée ici : l'adresse a pu être prise entre la
        // demande et la confirmation, et la contrainte de base ferait sinon
        // sortir une erreur serveur.
        $taken = User::query()
            ->where('email', $requested->email)
            ->whereKeyNot($user->getKey())
            ->exists();

        if ($taken) {
            return 'EMAIL_UNAVAILABLE';
        }

        DB::transaction(function () use ($user, $requested) {
            $user->forceFill(['email' => $requested->email])->save();

            $requested->delete();
        });

        return null;
    }

    public function cancel(User $user): bool
    {
        return EmailChangeRequest::query()->whereKey($user->getKey())->delete() > 0;
    }

    /**
     * Demande encore valide, le cas échéant. Une demande périmée est purgée au
     * passage.
     */
    public function pendingRequest(User $user): ?EmailChangeRequest
    {
        $requested = EmailChangeRequest::query()->find($user->getKey());

        if ($requested === null) {
            return null;
        }

        if ($requested->isExpired()) {
            $requested->delete();

            return null;
        }

        return $requested;
    }

    private function generateCode(): string
    {
        $length = max(4, (int) config('api.changement_email.longueur'));

        $code = '';

        for ($i = 0; $i < $length; $i++) {
            $code .= random_int(0, 9);
        }

        return $code;
    }

    private function ttl(): int
    {
        return max(1, (int) config('api.changement_email.ttl_minutes'));
    }

    private function maxAttempts(): int
    {
        return max(1, (int) config('api.changement_email.tentatives_max'));
    }
}

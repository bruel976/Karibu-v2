<?php

namespace App\Services\Identity;

use App\Models\UserGdprConsent;
use App\Support\Context;

/**
 * Consentement RGPD de l'acteur : une ligne par compte au maximum.
 */
class ConsentService
{
    /**
     * Consentement courant, ou son absence exprimée sous la même forme pour que
     * le client n'ait pas deux cas à traiter.
     *
     * @return UserGdprConsent|array<string, mixed>
     */
    public function current(Context $context): UserGdprConsent|array
    {
        return UserGdprConsent::query()->find($context->actor->getKey())
            ?? [
                'user_id' => $context->actor->getKey(),
                'accepted' => false,
                'accepted_at' => null,
                'revoked_at' => null,
            ];
    }

    public function record(Context $context, bool $accepted, ?string $ip): UserGdprConsent
    {
        return UserGdprConsent::query()->updateOrCreate(
            ['user_id' => $context->actor->getKey()],
            [
                'accepted' => $accepted,
                'accepted_at' => $accepted ? now() : null,
                'revoked_at' => $accepted ? null : now(),
                'ip' => $ip,
            ],
        );
    }

    /**
     * Révoque le consentement sans effacer la trace : la révocation elle-même
     * doit rester prouvable.
     */
    public function revoke(Context $context, ?string $ip): UserGdprConsent
    {
        return UserGdprConsent::query()->updateOrCreate(
            ['user_id' => $context->actor->getKey()],
            ['accepted' => false, 'revoked_at' => now(), 'ip' => $ip],
        );
    }
}

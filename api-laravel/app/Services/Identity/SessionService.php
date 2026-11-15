<?php

namespace App\Services\Identity;

use App\Exceptions\Domain\NotFound;
use App\Models\UserRefreshToken;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

/**
 * Sessions de l'acteur, une par appareil.
 *
 * Pas de création ici : les jetons sont émis par le module d'authentification.
 * Ce service permet de les lister et de les révoquer.
 */
class SessionService
{
    private const SORTABLE = ['created_at', 'expires_at'];

    public function paginate(Context $context, Criteria $criteria): LengthAwarePaginator
    {
        $query = UserRefreshToken::query()->where('user_id', $context->actor->getKey());

        if ($criteria->flag('valides')) {
            $query->valid();
        }

        $column = $criteria->sort !== null && in_array($criteria->sort, self::SORTABLE, true)
            ? $criteria->sort
            : 'created_at';

        return $query->orderBy($column, $criteria->direction)->paginate(perPage: $criteria->perPage);
    }

    /**
     * Révoque une session de l'acteur. Celle d'un autre compte est introuvable.
     */
    public function revoke(Context $context, string $id): void
    {
        $session = UserRefreshToken::query()
            ->where('user_id', $context->actor->getKey())
            ->whereKey($id)
            ->first();

        if ($session === null) {
            throw new NotFound('RESOURCE_NOT_FOUND', 'Cette ressource est introuvable.');
        }

        $session->delete();
    }

    public function revokeAll(Context $context): void
    {
        UserRefreshToken::query()->where('user_id', $context->actor->getKey())->delete();
    }
}

<?php

namespace App\Exceptions\Domain;

use Symfony\Component\HttpFoundation\Response;

/**
 * L'acteur est authentifié mais n'a pas le droit d'agir ainsi sur cette
 * ressource — porter atteinte au compte d'autrui, franchir un tenant.
 */
final class AccessDenied extends DomainFailure
{
    public function status(): int
    {
        return Response::HTTP_FORBIDDEN;
    }
}

<?php

namespace App\Exceptions\Domain;

use Symfony\Component\HttpFoundation\Response;

/**
 * La ressource n'existe pas, ou n'existe pas pour cet acteur : franchir un
 * tenant se solde par un 404, pas par un 403, afin de ne pas révéler qu'une
 * ressource existe ailleurs.
 */
final class NotFound extends DomainFailure
{
    public function status(): int
    {
        return Response::HTTP_NOT_FOUND;
    }
}

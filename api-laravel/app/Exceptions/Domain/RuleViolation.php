<?php

namespace App\Exceptions\Domain;

use Symfony\Component\HttpFoundation\Response;

/**
 * Les données sont bien formées mais violent une règle du domaine : tenant non
 * désigné, référence appartenant à un autre tenant, rôle sans tenant.
 */
final class RuleViolation extends DomainFailure
{
    public function status(): int
    {
        return Response::HTTP_UNPROCESSABLE_ENTITY;
    }
}

<?php

namespace App\Exceptions\Domain;

use Symfony\Component\HttpFoundation\Response;

/**
 * L'état actuel de la ressource empêche l'opération : doublon, période figée,
 * facture déjà réglée, ligne encore référencée.
 */
final class Conflict extends DomainFailure
{
    public function status(): int
    {
        return Response::HTTP_CONFLICT;
    }
}

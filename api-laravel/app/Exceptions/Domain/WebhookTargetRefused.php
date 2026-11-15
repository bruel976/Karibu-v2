<?php

namespace App\Exceptions\Domain;

use Symfony\Component\HttpFoundation\Response;

/**
 * Cible de webhook refusée : schéma, forme de l'URL, ou adresse interne.
 *
 * C'est un refus métier : il se rend en 422 à l'enregistrement d'un abonnement,
 * et sert de motif d'échec à une livraison. Son type propre permet à
 * l'émetteur de distinguer un refus définitif d'un incident réseau.
 */
class WebhookTargetRefused extends DomainFailure
{
    public function status(): int
    {
        return Response::HTTP_UNPROCESSABLE_ENTITY;
    }

    /**
     * Une résolution DNS en échec peut être un incident passager, donc
     * reprenable. Une cible interne ou un schéma refusé est une erreur de
     * configuration : la reprendre ne changerait rien.
     */
    public function isTransient(): bool
    {
        return $this->errorCode === 'WEBHOOK_URL_UNRESOLVED';
    }
}

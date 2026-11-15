<?php

namespace App\Services\Webhooks;

use App\Exceptions\Domain\NotFound;
use App\Models\WebhookDelivery;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

/**
 * Journal des tentatives de livraison d'un webhook.
 *
 * Lecture seule : ces lignes sont écrites par l'émetteur, pas par l'API. Le
 * cloisonnement vient de l'abonnement parent.
 *
 * Le filtre porte sur status et non sur un booléen de succès : une livraison
 * « en attente » d'une nouvelle tentative n'est ni un succès ni un échec, et
 * c'est la distinction que le tenant a besoin de voir.
 */
class WebhookDeliveryService
{
    private const SORTABLE = ['created_at', 'last_attempt_at', 'status_http'];

    public function __construct(private readonly WebhookService $webhooks) {}

    public function paginate(Context $context, string $webhookId, Criteria $criteria): LengthAwarePaginator
    {
        $query = $this->webhooks->find($context, $webhookId)->deliveries()->getQuery();

        if ($event = $criteria->text('event')) {
            $query->where('event', $event);
        }

        if ($status = $criteria->text('status')) {
            $query->where('status', $status);
        }

        $column = $criteria->sort !== null && in_array($criteria->sort, self::SORTABLE, true)
            ? $criteria->sort
            : 'created_at';

        return $query->orderBy($column, $criteria->direction)->paginate(perPage: $criteria->perPage);
    }

    public function find(Context $context, string $webhookId, string $deliveryId): WebhookDelivery
    {
        $delivery = $this->webhooks->find($context, $webhookId)
            ->deliveries()
            ->whereKey($deliveryId)
            ->first();

        if ($delivery === null) {
            throw new NotFound('RESOURCE_NOT_FOUND', 'Cette ressource est introuvable.');
        }

        return $delivery;
    }
}

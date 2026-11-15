<?php

namespace App\Http\Controllers\Api;

use App\Services\Webhooks\WebhookDeliveryService;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Journal des tentatives de livraison d'un webhook : lecture seule.
 */
class WebhookDeliveryController extends ApiController
{
    public function __construct(private readonly WebhookDeliveryService $deliveries) {}

    public function index(Request $request, string $webhookId): JsonResponse
    {
        return $this->paginated(
            $this->deliveries->paginate(Context::from($request), $webhookId, Criteria::from($request)),
        );
    }

    public function show(Request $request, string $webhookId, string $id): JsonResponse
    {
        return $this->data($this->deliveries->find(Context::from($request), $webhookId, $id));
    }
}

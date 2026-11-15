<?php

namespace App\Http\Controllers\Api;

use App\Rules\UrlWebhook;
use App\Services\Support\ResourceService;
use App\Services\Webhooks\WebhookContract;
use App\Services\Webhooks\WebhookService;
use App\Support\Context;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

/**
 * Abonnements webhook d'un tenant.
 */
class WebhookSubscriptionController extends ResourceController
{
    public function __construct(private readonly WebhookService $webhooks) {}

    protected function service(): ResourceService
    {
        return $this->webhooks;
    }

    /**
     * La création renvoie le secret en clair : c'est la seule fois où il est
     * visible.
     */
    public function store(Request $request): JsonResponse
    {
        return $this->created(
            $this->webhooks->createWithSecret(
                Context::from($request),
                $request->validate($this->rules(creating: true)),
            ),
        );
    }

    /**
     * Régénère le secret de signature.
     */
    public function regenerateSecret(Request $request, string $id): JsonResponse
    {
        return $this->data($this->webhooks->regenerateSecret(Context::from($request), $id));
    }

    /**
     * @return array<string, mixed>
     */
    protected function rules(bool $creating, ?string $id = null): array
    {
        $required = $creating ? 'required' : 'sometimes';

        return [
            'url' => [$required, 'url:http,https', 'max:500', new UrlWebhook],
            'events' => [$required, 'array', 'min:1'],
            // Un abonnement ne peut viser que des évènements réellement émis :
            // accepter un nom libre laisserait le tenant attendre des
            // livraisons qui ne viendraient jamais.
            'events.*' => ['string', Rule::in(WebhookContract::EVENTS)],
            'is_active' => ['sometimes', 'boolean'],
        ];
    }
}

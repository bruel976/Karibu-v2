<?php

namespace App\Http\Controllers\Api;

use App\Models\Subscription;
use App\Services\Billing\SubscriptionService;
use App\Services\Support\ResourceService;
use App\Support\Context;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

/**
 * Abonnements des tenants.
 */
class SubscriptionController extends ResourceController
{
    public function __construct(private readonly SubscriptionService $subscriptions) {}

    protected function service(): ResourceService
    {
        return $this->subscriptions;
    }

    /**
     * Abonnement courant d'un tenant, vu depuis la plateforme.
     */
    public function forTenant(Request $request, string $tenantId): JsonResponse
    {
        return $this->data($this->subscriptions->forTenant(Context::from($request), $tenantId));
    }

    /**
     * Abonnements dont l'échéance approche.
     */
    public function expiring(Request $request): JsonResponse
    {
        $data = $request->validate(['days' => ['sometimes', 'integer', 'min:1', 'max:365']]);

        return $this->data($this->subscriptions->expiring((int) ($data['days'] ?? 30)));
    }

    public function stats(): JsonResponse
    {
        return $this->data($this->subscriptions->stats());
    }

    public function changePlan(Request $request, string $tenantId): JsonResponse
    {
        $data = $request->validate([
            'plan_id' => ['required', 'string', 'exists:plans,id'],
        ]);

        return $this->data(
            $this->subscriptions->changePlan(Context::from($request), $tenantId, $data['plan_id']),
        );
    }

    public function renew(Request $request, string $tenantId): JsonResponse
    {
        $data = $request->validate([
            'days' => ['sometimes', 'integer', 'min:1', 'max:1095'],
        ]);

        return $this->data(
            $this->subscriptions->renew(Context::from($request), $tenantId, (int) ($data['days'] ?? 365)),
        );
    }

    public function suspend(Request $request, string $tenantId): JsonResponse
    {
        return $this->data($this->subscriptions->suspend(Context::from($request), $tenantId));
    }

    public function reactivate(Request $request, string $tenantId): JsonResponse
    {
        return $this->data($this->subscriptions->reactivate(Context::from($request), $tenantId));
    }

    /**
     * @return array<string, mixed>
     */
    protected function rules(bool $creating, ?string $id = null): array
    {
        $required = $creating ? 'required' : 'sometimes';

        return [
            'plan_id' => [$required, 'string', 'exists:plans,id'],
            'starts_on' => [$required, 'date'],
            'ends_on' => ['nullable', 'date', 'after_or_equal:starts_on'],
            'status' => ['sometimes', Rule::in(Subscription::STATUSES)],
        ];
    }
}

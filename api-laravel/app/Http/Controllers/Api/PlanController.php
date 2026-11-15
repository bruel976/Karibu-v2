<?php

namespace App\Http\Controllers\Api;

use App\Services\Billing\PlanService;
use App\Services\Support\ResourceService;
use App\Support\Context;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

/**
 * Grille tarifaire de la plateforme.
 */
class PlanController extends ResourceController
{
    public function __construct(private readonly PlanService $plans) {}

    protected function service(): ResourceService
    {
        return $this->plans;
    }

    /**
     * Grille publique, sans authentification.
     */
    public function publicPlans(): JsonResponse
    {
        return $this->data($this->plans->publicPlans());
    }

    /**
     * La fiche montre aussi les options incluses dans le forfait.
     */
    public function show(Request $request, string $id): JsonResponse
    {
        return $this->data($this->plans->detailWithOptions(Context::from($request), $id));
    }

    /**
     * @return array<string, mixed>
     */
    protected function rules(bool $creating, ?string $id = null): array
    {
        // L'identifiant est le code lisible du palier : il se choisit à la
        // création et ne change plus, des tenants le référencent.
        if (! $creating) {
            return [
                'name' => ['sometimes', 'string', 'max:120'],
                'monthly_price' => ['sometimes', 'numeric', 'min:0'],
                'description' => ['nullable', 'string'],
                'is_active' => ['sometimes', 'boolean'],
            ];
        }

        return [
            'id' => ['required', 'string', 'max:50', 'regex:/^[a-z0-9_-]+$/', Rule::unique('plans', 'id')],
            'name' => ['required', 'string', 'max:120'],
            'monthly_price' => ['required', 'numeric', 'min:0'],
            'description' => ['nullable', 'string'],
            'is_active' => ['sometimes', 'boolean'],
        ];
    }
}

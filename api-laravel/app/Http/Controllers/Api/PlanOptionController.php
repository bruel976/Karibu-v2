<?php

namespace App\Http\Controllers\Api;

use App\Services\Billing\PlanOptionService;
use App\Support\Context;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Options incluses dans un forfait.
 */
class PlanOptionController extends ApiController
{
    public function __construct(private readonly PlanOptionService $options) {}

    public function index(Request $request, string $planId): JsonResponse
    {
        return $this->data($this->options->options(Context::from($request), $planId));
    }

    public function store(Request $request, string $planId): JsonResponse
    {
        $data = $request->validate([
            'option_slug' => ['required', 'string', 'max:60', 'exists:platform_options,slug'],
        ]);

        return $this->created(
            $this->options->add(Context::from($request), $planId, $data['option_slug']),
        );
    }

    /**
     * Remplace la liste complète des options du forfait.
     */
    public function sync(Request $request, string $planId): JsonResponse
    {
        $data = $request->validate([
            'options' => ['present', 'array'],
            'options.*' => ['string', 'max:60', 'exists:platform_options,slug'],
        ]);

        return $this->data(
            $this->options->replace(Context::from($request), $planId, $data['options']),
        );
    }

    public function destroy(Request $request, string $planId, string $optionSlug): JsonResponse
    {
        $this->options->remove(Context::from($request), $planId, $optionSlug);

        return $this->noContent();
    }
}

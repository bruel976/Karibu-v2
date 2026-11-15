<?php

namespace App\Http\Controllers\Api;

use App\Services\Tenants\DisabledOptionService;
use App\Support\Context;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Options désactivées au niveau d'un tenant.
 */
class TenantDisabledOptionController extends ApiController
{
    public function __construct(private readonly DisabledOptionService $options) {}

    public function index(Request $request): JsonResponse
    {
        return $this->data($this->options->options(Context::from($request)));
    }

    public function store(Request $request): JsonResponse
    {
        $data = $request->validate([
            'option_slug' => ['required', 'string', 'max:60', 'exists:platform_options,slug'],
        ]);

        return $this->created(
            $this->options->disable(Context::from($request), $data['option_slug']),
        );
    }

    /**
     * Remplace la liste complète des options désactivées.
     */
    public function sync(Request $request): JsonResponse
    {
        $data = $request->validate([
            'options' => ['present', 'array'],
            'options.*' => ['string', 'max:60', 'exists:platform_options,slug'],
        ]);

        return $this->data(
            $this->options->replace(Context::from($request), $data['options']),
        );
    }

    public function destroy(Request $request, string $optionSlug): JsonResponse
    {
        $this->options->enable(Context::from($request), $optionSlug);

        return $this->noContent();
    }
}

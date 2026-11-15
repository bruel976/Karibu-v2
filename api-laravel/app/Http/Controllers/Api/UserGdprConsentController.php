<?php

namespace App\Http\Controllers\Api;

use App\Services\Identity\ConsentService;
use App\Support\Context;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Consentement RGPD de l'utilisateur courant.
 */
class UserGdprConsentController extends ApiController
{
    public function __construct(private readonly ConsentService $consents) {}

    public function show(Request $request): JsonResponse
    {
        return $this->data($this->consents->current(Context::from($request)));
    }

    public function store(Request $request): JsonResponse
    {
        $data = $request->validate(['accepted' => ['required', 'boolean']]);

        return $this->data(
            $this->consents->record(
                Context::from($request),
                (bool) $data['accepted'],
                $request->ip(),
            ),
        );
    }

    public function destroy(Request $request): JsonResponse
    {
        return $this->data($this->consents->revoke(Context::from($request), $request->ip()));
    }
}

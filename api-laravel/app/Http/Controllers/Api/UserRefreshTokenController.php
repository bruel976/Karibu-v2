<?php

namespace App\Http\Controllers\Api;

use App\Services\Identity\SessionService;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Sessions de l'utilisateur courant, une par appareil.
 */
class UserRefreshTokenController extends ApiController
{
    public function __construct(private readonly SessionService $sessions) {}

    public function index(Request $request): JsonResponse
    {
        return $this->paginated(
            $this->sessions->paginate(Context::from($request), Criteria::from($request)),
        );
    }

    public function destroy(Request $request, string $id): JsonResponse
    {
        $this->sessions->revoke(Context::from($request), $id);

        return $this->noContent();
    }

    /**
     * Révoque toutes les sessions de l'utilisateur.
     */
    public function destroyAll(Request $request): JsonResponse
    {
        $this->sessions->revokeAll(Context::from($request));

        return $this->noContent();
    }
}

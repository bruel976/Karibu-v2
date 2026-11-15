<?php

namespace App\Http\Controllers\Api;

use App\Services\Platform\PermissionService;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Autorisations de la plateforme : lecture seule.
 */
class PermissionController extends ApiController
{
    public function __construct(private readonly PermissionService $permissions) {}

    public function index(Request $request): JsonResponse
    {
        return $this->paginated(
            $this->permissions->paginate(Context::from($request), Criteria::from($request)),
        );
    }

    public function show(Request $request, string $id): JsonResponse
    {
        return $this->data($this->permissions->find(Context::from($request), $id));
    }

    /**
     * Autorisations de l'utilisateur courant, sous la forme slug => portée.
     */
    public function mine(Request $request): JsonResponse
    {
        return $this->data($this->permissions->forActor(Context::from($request)));
    }
}

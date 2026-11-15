<?php

namespace App\Http\Controllers\Api;

use App\Services\Platform\RoleService;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Rôles de la plateforme : lecture seule.
 */
class RoleController extends ApiController
{
    public function __construct(private readonly RoleService $roles) {}

    public function index(Request $request): JsonResponse
    {
        return $this->paginated(
            $this->roles->paginate(Context::from($request), Criteria::from($request)),
        );
    }

    public function show(Request $request, string $id): JsonResponse
    {
        return $this->data($this->roles->find(Context::from($request), $id));
    }
}

<?php

namespace App\Http\Controllers\Api;

use App\Services\Platform\AuditLogService;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Journal d'audit : lecture seule.
 */
class AuditLogController extends ApiController
{
    public function __construct(private readonly AuditLogService $log) {}

    public function index(Request $request): JsonResponse
    {
        return $this->paginated(
            $this->log->paginate(Context::from($request), Criteria::from($request)),
        );
    }

    public function show(Request $request, string $id): JsonResponse
    {
        return $this->data($this->log->find(Context::from($request), $id));
    }
}

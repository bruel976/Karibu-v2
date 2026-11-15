<?php

namespace App\Http\Controllers\Api;

use App\Services\Platform\PlatformDashboardService;
use Illuminate\Http\JsonResponse;

/**
 * Vues d'ensemble de la plateforme : tableau de bord et analytics.
 */
class PlatformDashboardController extends ApiController
{
    public function __construct(private readonly PlatformDashboardService $dashboard) {}

    public function overview(): JsonResponse
    {
        return $this->data($this->dashboard->overview());
    }

    public function mrr(): JsonResponse
    {
        return $this->data($this->dashboard->mrr());
    }

    public function planDistribution(): JsonResponse
    {
        return $this->data($this->dashboard->planDistribution());
    }
}

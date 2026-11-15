<?php

namespace App\Http\Controllers\Api;

use App\Services\Support\ResourceService;
use App\Services\Tenants\PayrollFileService;

/**
 * Dossiers de paie (entités juridiques) d'un tenant.
 */
class TenantPayrollFileController extends ResourceController
{
    public function __construct(private readonly PayrollFileService $payrollFiles) {}

    protected function service(): ResourceService
    {
        return $this->payrollFiles;
    }

    /**
     * @return array<string, mixed>
     */
    protected function rules(bool $creating, ?string $id = null): array
    {
        return [
            'number' => [$creating ? 'required' : 'sometimes', 'string', 'max:50'],
            'establishments' => ['sometimes', 'array'],
            'establishments.*' => ['string', 'max:120'],
        ];
    }
}

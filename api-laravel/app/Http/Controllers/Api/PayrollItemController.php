<?php

namespace App\Http\Controllers\Api;

use App\Services\Payroll\PayrollItemService;
use App\Services\Support\ResourceService;

/**
 * Catalogue de rubriques de paie d'un tenant.
 */
class PayrollItemController extends ResourceController
{
    public function __construct(private readonly PayrollItemService $payrollItems) {}

    protected function service(): ResourceService
    {
        return $this->payrollItems;
    }

    /**
     * @return array<string, mixed>
     */
    protected function rules(bool $creating, ?string $id = null): array
    {
        $required = $creating ? 'required' : 'sometimes';

        return [
            'code' => [$required, 'string', 'max:50'],
            'label' => [$required, 'string', 'max:191'],
            'type' => [$required, 'string', 'max:50'],
            'is_active' => ['sometimes', 'boolean'],
            'is_system' => ['sometimes', 'boolean'],
        ];
    }
}

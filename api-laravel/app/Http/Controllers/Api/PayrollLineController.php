<?php

namespace App\Http\Controllers\Api;

use App\Services\Payroll\PayrollLineService;
use App\Services\Support\ResourceService;

/**
 * Lignes de ventilation de paie.
 */
class PayrollLineController extends ResourceController
{
    public function __construct(private readonly PayrollLineService $lines) {}

    protected function service(): ResourceService
    {
        return $this->lines;
    }

    /**
     * @return array<string, mixed>
     */
    protected function rules(bool $creating, ?string $id = null): array
    {
        $required = $creating ? 'required' : 'sometimes';

        return [
            'employee_id' => [$required, 'uuid', 'exists:users,id'],
            'period' => [$required, 'string', 'date_format:Y-m'],
            'canonical_code' => [$required, 'string', 'max:50'],
            'quantity_minutes' => [$required, 'integer', 'min:0'],
            'unit' => [$required, 'string', 'max:30'],
            'payroll_number' => ['nullable', 'string', 'max:50'],
            'payroll_file' => ['nullable', 'string', 'max:50'],
            'establishment' => ['nullable', 'string', 'max:120'],
        ];
    }
}

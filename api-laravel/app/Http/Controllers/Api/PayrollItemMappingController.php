<?php

namespace App\Http\Controllers\Api;

use App\Services\Payroll\PayrollItemMappingService;
use App\Services\Support\ResourceService;

/**
 * Correspondances rubrique canonique -> code du logiciel de paie cible.
 */
class PayrollItemMappingController extends ResourceController
{
    public function __construct(private readonly PayrollItemMappingService $mappings) {}

    protected function service(): ResourceService
    {
        return $this->mappings;
    }

    /**
     * @return array<string, mixed>
     */
    protected function rules(bool $creating, ?string $id = null): array
    {
        $required = $creating ? 'required' : 'sometimes';

        return [
            'payroll_item_id' => [$required, 'uuid', 'exists:payroll_items,id'],
            'target_software' => [$required, 'string', 'max:50'],
            'target_code' => [$required, 'string', 'max:50'],
        ];
    }
}

<?php

namespace App\Http\Controllers\Api;

use App\Models\PayrollPeriod;
use App\Services\Payroll\PayrollPeriodService;
use App\Services\Support\ResourceService;
use Illuminate\Validation\Rule;

/**
 * Périodes de paie et leur statut de figeage.
 */
class PayrollPeriodController extends ResourceController
{
    public function __construct(private readonly PayrollPeriodService $periods) {}

    protected function service(): ResourceService
    {
        return $this->periods;
    }

    /**
     * @return array<string, mixed>
     */
    protected function rules(bool $creating, ?string $id = null): array
    {
        // Une période créée déclare son mois ; ensuite, seul son statut change.
        if (! $creating) {
            return ['status' => ['required', Rule::in(PayrollPeriod::STATUSES)]];
        }

        return [
            'period' => ['required', 'string', 'date_format:Y-m'],
            'status' => ['sometimes', Rule::in(PayrollPeriod::STATUSES)],
        ];
    }
}

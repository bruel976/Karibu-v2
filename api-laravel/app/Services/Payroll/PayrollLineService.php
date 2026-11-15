<?php

namespace App\Services\Payroll;

use App\Exceptions\Domain\Conflict;
use App\Models\PayrollLine;
use App\Models\PayrollPeriod;
use App\Models\User;
use App\Services\Support\ResourceService;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;

/**
 * Lignes de ventilation de paie.
 *
 * Une période fermée est figée : plus aucune écriture n'est acceptée dessus, ni
 * création, ni modification, ni suppression.
 */
class PayrollLineService extends ResourceService
{
    protected array $sortable = ['period', 'canonical_code', 'generated_at'];

    protected string $defaultSort = 'period';

    protected string $duplicateMessage = 'Une ligne existe déjà pour cet employé, cette période et cette rubrique.';

    protected function model(): string
    {
        return PayrollLine::class;
    }

    protected function applyFilters(Builder $query, Criteria $criteria, Context $context): void
    {
        foreach (['period', 'employee_id', 'canonical_code'] as $column) {
            if ($value = $criteria->text($column)) {
                $query->where($column, $value);
            }
        }
    }

    protected function beforeCreate(Context $context, array $data): array
    {
        $tenantId = (string) $data['tenant_id'];

        $this->requireOpenPeriod((string) $data['period'], $tenantId);
        $this->requireTenantEmployee($data['employee_id'] ?? null, $tenantId);

        return $data;
    }

    protected function beforeUpdate(Context $context, Model $model, array $data): array
    {
        $this->requireOpenPeriod((string) $model->period, (string) $model->tenant_id);
        $this->requireTenantEmployee($data['employee_id'] ?? null, (string) $model->tenant_id);

        return $data;
    }

    protected function beforeDelete(Context $context, Model $model): void
    {
        $this->requireOpenPeriod((string) $model->period, (string) $model->tenant_id);
    }

    /**
     * Le statut est cherché dans le tenant de la ligne : le scope global ne
     * filtre rien pour un super_admin, et une période homonyme d'un autre
     * tenant figerait alors les mauvaises lignes.
     */
    private function requireOpenPeriod(string $period, string $tenantId): void
    {
        $period = PayrollPeriod::query()
            ->withoutGlobalScope('tenant')
            ->where('tenant_id', $tenantId)
            ->where('period', $period)
            ->first();

        if ($period?->isClosed()) {
            throw new Conflict(
                'PERIOD_CLOSED',
                "La période {$period} est fermée, ses lignes de paie sont figées.",
            );
        }
    }

    private function requireTenantEmployee(?string $employeeId, string $tenantId): void
    {
        $this->requireSameTenant(
            User::class,
            $employeeId,
            $tenantId,
            'EMPLOYEE_OUTSIDE_TENANT',
            "Cet employé n'appartient pas au tenant de la ligne de paie.",
        );
    }
}

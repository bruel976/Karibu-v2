<?php

namespace App\Services\Payroll;

use App\Exceptions\Domain\NotFound;
use App\Models\PayrollItem;
use App\Models\PayrollItemMapping;
use App\Services\Support\ResourceService;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;

/**
 * Correspondances rubrique canonique -> code du logiciel de paie cible.
 */
class PayrollItemMappingService extends ResourceService
{
    protected array $sortable = ['target_software', 'target_code'];

    protected string $defaultSort = 'target_software';

    protected array $listRelations = ['payrollItem'];

    protected array $detailRelations = ['payrollItem'];

    protected string $duplicateMessage = 'Cette rubrique a déjà un mapping pour ce logiciel cible.';

    protected function model(): string
    {
        return PayrollItemMapping::class;
    }

    protected function applyFilters(Builder $query, Criteria $criteria, Context $context): void
    {
        if ($software = $criteria->text('target_software')) {
            $query->where('target_software', $software);
        }

        if ($payrollItem = $criteria->text('payroll_item_id')) {
            $query->where('payroll_item_id', $payrollItem);
        }
    }

    protected function beforeCreate(Context $context, array $data): array
    {
        $this->requireTenantPayrollItem($data['payroll_item_id'] ?? null, (string) $data['tenant_id']);

        return $data;
    }

    protected function beforeUpdate(Context $context, Model $model, array $data): array
    {
        if (isset($data['payroll_item_id'])) {
            $this->requireTenantPayrollItem($data['payroll_item_id'], (string) $model->tenant_id);
        }

        return $data;
    }

    /**
     * La rubrique visée doit appartenir au tenant du mapping.
     *
     * Une règle exists: ne garantit que son existence : le scope global n'y
     * supplée pas, il ne filtre rien pour un super_admin. Le refus est un 404 et
     * non un 422, pour ne pas révéler qu'une rubrique de ce code existe ailleurs.
     */
    private function requireTenantPayrollItem(?string $payrollItemId, string $tenantId): void
    {
        if ($payrollItemId === null || $payrollItemId === '') {
            return;
        }

        $exists = PayrollItem::query()
            ->withoutGlobalScope('tenant')
            ->where('tenant_id', $tenantId)
            ->whereKey($payrollItemId)
            ->exists();

        if (! $exists) {
            throw new NotFound('RESOURCE_NOT_FOUND', 'Cette ressource est introuvable.');
        }
    }
}

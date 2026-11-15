<?php

namespace App\Services\Payroll;

use App\Exceptions\Domain\Conflict;
use App\Models\PayrollItem;
use App\Services\Support\ResourceService;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;

/**
 * Catalogue de rubriques de paie d'un tenant.
 */
class PayrollItemService extends ResourceService
{
    protected array $sortable = ['code', 'label', 'type'];

    protected string $defaultSort = 'code';

    protected array $detailRelations = ['mappings'];

    protected string $duplicateMessage = 'Ce code de rubrique existe déjà pour ce tenant.';

    protected function model(): string
    {
        return PayrollItem::class;
    }

    protected function applyFilters(Builder $query, Criteria $criteria, Context $context): void
    {
        if ($type = $criteria->text('type')) {
            $query->where('type', $type);
        }

        if (($active = $criteria->boolean('is_active')) !== null) {
            $query->where('is_active', $active);
        }
    }

    /**
     * Une rubrique système fait partie du socle de calcul : la supprimer
     * casserait la ventilation des périodes déjà générées.
     */
    protected function beforeDelete(Context $context, Model $model): void
    {
        if ($model->is_system) {
            throw new Conflict(
                'SYSTEM_RUBRIQUE',
                'Une rubrique système ne peut pas être supprimée.',
            );
        }
    }
}

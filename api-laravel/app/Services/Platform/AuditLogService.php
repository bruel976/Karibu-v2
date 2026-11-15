<?php

namespace App\Services\Platform;

use App\Models\AuditLog;
use App\Services\Support\ResourceService;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Database\Eloquent\Builder;

/**
 * Journal d'audit, en lecture seule.
 *
 * Les entrées sont écrites par les actions métier elles-mêmes ; les exposer en
 * écriture retirerait au journal sa valeur de preuve, aussi ce service n'offre
 * ni création ni modification.
 */
class AuditLogService extends ResourceService
{
    protected array $sortable = ['created_at', 'action'];

    protected string $defaultSort = 'created_at';

    protected array $detailRelations = ['actor'];

    protected function model(): string
    {
        return AuditLog::class;
    }

    protected function applyFilters(Builder $query, Criteria $criteria, Context $context): void
    {
        foreach (['action', 'actor_id', 'target_type'] as $column) {
            if ($value = $criteria->text($column)) {
                $query->where($column, $value);
            }
        }

        if ($from = $criteria->text('du')) {
            $query->where('created_at', '>=', $from);
        }

        if ($to = $criteria->text('au')) {
            $query->where('created_at', '<=', $to);
        }
    }
}

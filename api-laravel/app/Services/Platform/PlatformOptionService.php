<?php

namespace App\Services\Platform;

use App\Models\PlatformOption;
use App\Services\Support\ResourceService;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Database\Eloquent\Builder;

/**
 * Options activables de la plateforme.
 */
class PlatformOptionService extends ResourceService
{
    protected bool $tenantScoped = false;

    protected array $sortable = ['slug', 'name'];

    protected string $defaultSort = 'slug';

    protected function model(): string
    {
        return PlatformOption::class;
    }

    protected function applyFilters(Builder $query, Criteria $criteria, Context $context): void
    {
        if (($active = $criteria->boolean('is_active')) !== null) {
            $query->where('is_active', $active);
        }
    }
}

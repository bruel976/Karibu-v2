<?php

namespace App\Services\Platform;

use App\Models\Permission;
use App\Services\Support\ResourceService;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Database\Eloquent\Builder;

/**
 * Autorisations de la plateforme, en lecture seule pour les mêmes raisons que
 * les rôles.
 */
class PermissionService extends ResourceService
{
    protected bool $tenantScoped = false;

    protected array $sortable = ['module', 'id'];

    protected string $defaultSort = 'module';

    protected array $listRelations = ['roles:id,label'];

    protected array $detailRelations = ['roles:id,label'];

    protected function model(): string
    {
        return Permission::class;
    }

    protected function applyFilters(Builder $query, Criteria $criteria, Context $context): void
    {
        if ($module = $criteria->text('module')) {
            $query->where('module', $module);
        }

        if (($public = $criteria->boolean('is_public')) !== null) {
            $query->where('is_public', $public);
        }
    }

    /**
     * Autorisations de l'acteur, sous la forme slug => portée.
     *
     * @return array{role: string, permissions: array<string, string>}
     */
    public function forActor(Context $context): array
    {
        return [
            'role' => (string) $context->actor->role,
            'permissions' => $context->actor->permissions(),
        ];
    }
}

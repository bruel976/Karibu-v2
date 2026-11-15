<?php

namespace App\Services\Platform;

use App\Models\Role;
use App\Services\Support\ResourceService;
use App\Support\Context;
use Illuminate\Database\Eloquent\Builder;

/**
 * Rôles de la plateforme, en lecture seule.
 *
 * La matrice docs/permissions-matrix-conception.json est la source de vérité,
 * chargée par PermissionMatrixSeeder : créer un rôle par l'API ferait diverger
 * la base de la matrice.
 */
class RoleService extends ResourceService
{
    protected bool $tenantScoped = false;

    protected array $sortable = ['level', 'id', 'label'];

    protected string $defaultSort = 'level';

    protected array $detailRelations = ['permissions'];

    protected function model(): string
    {
        return Role::class;
    }

    protected function query(Context $context): Builder
    {
        return Role::query()->withCount('permissions');
    }
}

<?php

namespace App\Models\Concerns;

use App\Models\Tenant;
use App\Models\User;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/**
 * Cloisonnement multi-tenant.
 *
 * Toute requête faite au nom d'un utilisateur rattaché à un tenant est
 * automatiquement filtrée sur ce tenant, et tenant_id est rempli à la création.
 * Le super_admin traverse les frontières : aucun filtre ne lui est appliqué.
 *
 * Les traitements système (jobs, seeders, console) tournent sans utilisateur
 * authentifié et voient donc toutes les données ; utiliser tousTenants() pour
 * l'expliciter dans le code.
 */
trait BelongsToTenant
{
    public static function bootBelongsToTenant(): void
    {
        static::addGlobalScope('tenant', function (Builder $builder) {
            $user = auth()->user();

            if ($user instanceof User && ! $user->isSuperAdmin() && $user->tenant_id !== null) {
                $builder->where($builder->getModel()->qualifyColumn('tenant_id'), $user->tenant_id);
            }
        });

        static::creating(function (Model $model) {
            $user = auth()->user();

            if ($model->getAttribute('tenant_id') === null && $user instanceof User && $user->tenant_id !== null) {
                $model->setAttribute('tenant_id', $user->tenant_id);
            }
        });
    }

    /**
     * @return BelongsTo<Tenant, $this>
     */
    public function tenant(): BelongsTo
    {
        return $this->belongsTo(Tenant::class);
    }

    /**
     * Lève le cloisonnement, pour les usages plateforme assumés.
     *
     * @param  Builder<$this>  $query
     * @return Builder<$this>
     */
    public function scopeAllTenants(Builder $query): Builder
    {
        return $query->withoutGlobalScope('tenant');
    }
}

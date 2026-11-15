<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Support\Facades\DB;

/**
 * Palier de la grille tarifaire. La clé primaire est le code lisible du forfait.
 */
class Plan extends Model
{
    public const UPDATED_AT = null;

    protected $table = 'plans';

    public $incrementing = false;

    protected $keyType = 'string';

    protected $fillable = ['id', 'name', 'monthly_price', 'description', 'is_active'];

    protected function casts(): array
    {
        return [
            'monthly_price' => 'decimal:2',
            'is_active' => 'boolean',
            'created_at' => 'datetime',
        ];
    }

    /**
     * @return HasMany<Tenant, $this>
     */
    public function tenants(): HasMany
    {
        return $this->hasMany(Tenant::class);
    }

    /**
     * @return HasMany<Subscription, $this>
     */
    public function subscriptions(): HasMany
    {
        return $this->hasMany(Subscription::class);
    }

    /**
     * Options incluses dans le forfait, lues dans la table forfait_options.
     *
     * @return list<string>
     */
    public function optionSlugs(): array
    {
        return DB::table('plan_options')
            ->where('plan_id', $this->getKey())
            ->orderBy('option_slug')
            ->pluck('option_slug')
            ->all();
    }

    /**
     * @param  Builder<$this>  $query
     * @return Builder<$this>
     */
    public function scopeActive(Builder $query): Builder
    {
        return $query->where('is_active', true);
    }
}

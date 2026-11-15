<?php

namespace App\Models;

use App\Models\Concerns\BelongsToTenant;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

/**
 * Rubrique de paie du catalogue d'un tenant (heures normales, majorations…).
 */
class PayrollItem extends Model
{
    use BelongsToTenant, HasUuids;

    protected $table = 'payroll_items';

    public $timestamps = false;

    protected $fillable = ['tenant_id', 'code', 'label', 'type', 'is_active', 'is_system'];

    protected function casts(): array
    {
        return [
            'is_active' => 'boolean',
            'is_system' => 'boolean',
        ];
    }

    /**
     * @return HasMany<PayrollItemMapping, $this>
     */
    public function mappings(): HasMany
    {
        return $this->hasMany(PayrollItemMapping::class, 'payroll_item_id');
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

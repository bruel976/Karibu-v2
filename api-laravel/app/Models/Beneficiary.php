<?php

namespace App\Models;

use App\Models\Concerns\BelongsToTenant;
use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

/**
 * Personne suivie par un tenant et visitée par ses employés.
 */
class Beneficiary extends Model
{
    use BelongsToTenant, HasUuids;

    protected $table = 'beneficiaries';

    protected $fillable = [
        'tenant_id',
        'last_name',
        'first_name',
        'address',
        'phone',
        'notes',
        'reference_signature',
        'status',
    ];

    protected function casts(): array
    {
        return [
            'created_at' => 'datetime',
            'updated_at' => 'datetime',
        ];
    }

    /**
     * @return HasMany<PointageSession, $this>
     */
    public function pointages(): HasMany
    {
        return $this->hasMany(PointageSession::class, 'beneficiary_id');
    }

    public function getFullNameAttribute(): string
    {
        return trim("{$this->first_name} {$this->last_name}");
    }
}

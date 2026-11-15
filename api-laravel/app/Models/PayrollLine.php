<?php

namespace App\Models;

use App\Models\Concerns\BelongsToTenant;
use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/**
 * Ligne de ventilation figée : un employé, une période, une rubrique.
 *
 * Le quadruplet (tenant, employé, période, code) est unique en base, ce qui rend
 * la régénération idempotente.
 */
class PayrollLine extends Model
{
    use BelongsToTenant, HasUuids;

    public const CREATED_AT = 'generated_at';

    public const UPDATED_AT = null;

    protected $table = 'payroll_lines';

    protected $fillable = [
        'tenant_id',
        'employee_id',
        'period',
        'canonical_code',
        'quantity_minutes',
        'unit',
        'payroll_number',
        'payroll_file',
        'establishment',
    ];

    protected function casts(): array
    {
        return [
            'quantity_minutes' => 'integer',
            'generated_at' => 'datetime',
        ];
    }

    /**
     * @return BelongsTo<User, $this>
     */
    public function employee(): BelongsTo
    {
        return $this->belongsTo(User::class, 'employee_id');
    }
}

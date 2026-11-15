<?php

namespace App\Models;

use App\Models\Concerns\BelongsToTenant;
use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;

/**
 * Période de paie et son statut de figeage.
 */
class PayrollPeriod extends Model
{
    use BelongsToTenant, HasUuids;

    public const STATUSES = ['open', 'closed'];

    protected $table = 'payroll_periods';

    protected $fillable = ['tenant_id', 'period', 'status', 'closed_at'];

    protected function casts(): array
    {
        return [
            'closed_at' => 'datetime',
            'created_at' => 'datetime',
            'updated_at' => 'datetime',
        ];
    }

    public function isClosed(): bool
    {
        return $this->status === 'closed';
    }
}

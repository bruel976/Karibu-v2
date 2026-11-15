<?php

namespace App\Models;

use App\Models\Concerns\BelongsToTenant;
use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;

/**
 * Entité juridique du tenant utilisée pour la paie.
 */
class TenantPayrollFile extends Model
{
    use BelongsToTenant, HasUuids;

    protected $table = 'tenant_payroll_files';

    public $timestamps = false;

    protected $fillable = ['tenant_id', 'number', 'establishments'];

    protected function casts(): array
    {
        return [
            'establishments' => 'array',
        ];
    }
}

<?php

namespace App\Models;

use App\Models\Concerns\BelongsToTenant;
use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/**
 * Correspondance entre une rubrique canonique et le code attendu par le
 * logiciel de paie cible.
 */
class PayrollItemMapping extends Model
{
    use BelongsToTenant, HasUuids;

    protected $table = 'payroll_item_mappings';

    public $timestamps = false;

    protected $fillable = ['tenant_id', 'payroll_item_id', 'target_software', 'target_code'];

    /**
     * @return BelongsTo<PayrollItem, $this>
     */
    public function payrollItem(): BelongsTo
    {
        return $this->belongsTo(PayrollItem::class, 'payroll_item_id');
    }
}

<?php

namespace App\Models;

use App\Models\Concerns\BelongsToTenant;
use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

/**
 * Facture émise à un tenant.
 */
class Invoice extends Model
{
    use BelongsToTenant, HasUuids;

    public const STATUSES = ['pending', 'paid', 'cancelled', 'overdue'];

    public const UPDATED_AT = null;

    protected $table = 'invoices';

    protected $fillable = [
        'tenant_id',
        'number',
        'issued_on',
        'due_on',
        'amount_excl_tax',
        'amount_incl_tax',
        'status',
    ];

    protected function casts(): array
    {
        return [
            'issued_on' => 'date',
            'due_on' => 'date',
            'amount_excl_tax' => 'decimal:2',
            'amount_incl_tax' => 'decimal:2',
            'created_at' => 'datetime',
        ];
    }

    /**
     * @return HasMany<InvoiceLine, $this>
     */
    public function lines(): HasMany
    {
        return $this->hasMany(InvoiceLine::class, 'invoice_id');
    }
}

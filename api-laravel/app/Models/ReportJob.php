<?php

namespace App\Models;

use App\Models\Concerns\BelongsToTenant;
use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/**
 * Demande de rapport. Le fichier produit vit sur le disque ; cette ligne en
 * porte l'état et le chemin.
 */
class ReportJob extends Model
{
    use BelongsToTenant, HasUuids;

    public const TYPES = ['monthly', 'custom'];

    public const FORMATS = ['pdf', 'xlsx'];

    public const STATUS_PENDING = 'pending';

    public const STATUS_RUNNING = 'running';

    public const STATUS_DONE = 'done';

    public const STATUS_FAILED = 'failed';

    protected $table = 'report_jobs';

    protected $fillable = [
        'tenant_id',
        'requested_by',
        'type',
        'start_date',
        'end_date',
        'employee_ids',
        'format',
        'options',
        'status',
        'progress',
        'error',
        'file_path',
        'size_bytes',
        'expires_at',
        'finished_at',
    ];

    protected function casts(): array
    {
        return [
            'start_date' => 'date:Y-m-d',
            'end_date' => 'date:Y-m-d',
            'employee_ids' => 'array',
            'options' => 'array',
            'progress' => 'integer',
            'size_bytes' => 'integer',
            'expires_at' => 'datetime',
            'finished_at' => 'datetime',
            'created_at' => 'datetime',
            'updated_at' => 'datetime',
        ];
    }

    public function isReady(): bool
    {
        return $this->status === self::STATUS_DONE && $this->file_path !== null;
    }

    public function hasExpired(): bool
    {
        return $this->expires_at !== null && $this->expires_at->isPast();
    }

    /**
     * @return BelongsTo<User, $this>
     */
    public function requester(): BelongsTo
    {
        return $this->belongsTo(User::class, 'requested_by');
    }

    /**
     * @return BelongsTo<Tenant, $this>
     */
    public function tenant(): BelongsTo
    {
        return $this->belongsTo(Tenant::class);
    }
}

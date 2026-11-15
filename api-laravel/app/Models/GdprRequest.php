<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/**
 * Demande RGPD d'un utilisateur : export ou suppression de ses données.
 */
class GdprRequest extends Model
{
    use HasUuids;

    public const TYPES = ['export', 'deletion'];

    public const STATUSES = ['pending', 'in_progress', 'processed', 'rejected'];

    public const UPDATED_AT = null;

    protected $table = 'gdpr_requests';

    protected $fillable = ['user_id', 'type', 'status', 'result_url', 'processed_at'];

    protected function casts(): array
    {
        return [
            'created_at' => 'datetime',
            'processed_at' => 'datetime',
        ];
    }

    /**
     * @return BelongsTo<User, $this>
     */
    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }
}

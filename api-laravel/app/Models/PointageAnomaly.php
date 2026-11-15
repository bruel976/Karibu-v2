<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/**
 * Anomalie constatée sur un pointage (retard, GPS incohérent, oubli de départ).
 *
 * Cycle de vie : ouverte à la détection, puis résolue (le fait est corrigé) ou
 * justifiée (le gestionnaire tranche qu'elle ne vaut pas). Le source distingue
 * la détection automatique, le balayage planifié et l'ajout manuel : la
 * re-détection après correction ne touche jamais une décision humaine.
 */
class PointageAnomaly extends Model
{
    use HasUuids;

    public const STATUS_OPEN = 'open';

    public const STATUS_RESOLVED = 'resolved';

    public const STATUS_DISMISSED = 'dismissed';

    public const STATUSES = [self::STATUS_OPEN, self::STATUS_RESOLVED, self::STATUS_DISMISSED];

    public const SOURCE_AUTO = 'auto';

    public const SOURCE_SCANNER = 'scanner';

    public const SOURCE_MANUAL = 'manual';

    public const CREATED_AT = 'detected_at';

    protected $table = 'pointage_anomalies';

    protected $fillable = [
        'pointage_session_id',
        'type',
        'message',
        'status',
        'resolved_at',
        'resolved_by',
        'resolution_note',
        'source',
    ];

    protected function casts(): array
    {
        return [
            'detected_at' => 'datetime',
            'resolved_at' => 'datetime',
        ];
    }

    /**
     * @return BelongsTo<PointageSession, $this>
     */
    public function pointage(): BelongsTo
    {
        return $this->belongsTo(PointageSession::class, 'pointage_session_id');
    }

    /**
     * @return BelongsTo<User, $this>
     */
    public function resolver(): BelongsTo
    {
        return $this->belongsTo(User::class, 'resolved_by');
    }
}

<?php

namespace App\Models;

use App\Models\Concerns\BelongsToTenant;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

/**
 * Intervention terrain : une arrivée, puis un départ.
 *
 * duree_minutes et mission_ouverte_cle sont calculées par MySQL et ne sont
 * jamais écrites par l'application.
 */
class PointageSession extends Model
{
    use BelongsToTenant, HasUuids;

    public const STATUSES = ['not_started', 'in_progress', 'completed', 'anomaly'];

    /**
     * Colonnes renvoyées en liste : les signatures et photos base64 sont
     * volumineuses et réservées à la fiche détaillée.
     *
     * @var list<string>
     */
    public const LIST_COLUMNS = [
        'id', 'tenant_id', 'employee_id', 'beneficiary_id', 'employee_name', 'date',
        'location', 'arrival_time', 'arrival_timestamp', 'arrival_lat', 'arrival_lng',
        'arrival_address', 'departure_time', 'departure_timestamp', 'departure_lat', 'departure_lng',
        'departure_address', 'duration_minutes', 'status', 'created_at', 'updated_at',
    ];

    protected $table = 'pointage_sessions';

    protected $fillable = [
        'tenant_id',
        'employee_id',
        'beneficiary_id',
        'employee_name',
        'date',
        'location',
        'arrival_time',
        'arrival_timestamp',
        'arrival_lat',
        'arrival_lng',
        'arrival_address',
        'arrival_gps_accuracy',
        'arrival_employee_signature',
        'arrival_beneficiary_signature',
        'arrival_beneficiary_name',
        'arrival_photo',
        'arrival_device_id',
        'arrival_captured_time',
        'arrival_captured_date',
        'departure_time',
        'departure_timestamp',
        'departure_lat',
        'departure_lng',
        'departure_address',
        'departure_gps_accuracy',
        'departure_employee_signature',
        'departure_beneficiary_signature',
        'departure_beneficiary_name',
        'departure_photo',
        'departure_device_id',
        'status',
    ];

    protected function casts(): array
    {
        return [
            'date' => 'date',
            'arrival_timestamp' => 'datetime',
            'departure_timestamp' => 'datetime',
            'arrival_captured_date' => 'date',
            'arrival_lat' => 'decimal:8',
            'arrival_lng' => 'decimal:8',
            'departure_lat' => 'decimal:8',
            'departure_lng' => 'decimal:8',
            'arrival_gps_accuracy' => 'decimal:2',
            'departure_gps_accuracy' => 'decimal:2',
            'duration_minutes' => 'integer',
            'created_at' => 'datetime',
            'updated_at' => 'datetime',
        ];
    }

    /**
     * @return BelongsTo<User, $this>
     */
    public function employee(): BelongsTo
    {
        return $this->belongsTo(User::class, 'employee_id');
    }

    /**
     * @return BelongsTo<Beneficiary, $this>
     */
    public function beneficiary(): BelongsTo
    {
        return $this->belongsTo(Beneficiary::class, 'beneficiary_id');
    }

    /**
     * @return HasMany<PointageAnomaly, $this>
     */
    public function anomalies(): HasMany
    {
        return $this->hasMany(PointageAnomaly::class, 'pointage_session_id');
    }

    /**
     * Mission commencée dont le départ n'est pas encore pointé.
     *
     * @param  Builder<$this>  $query
     * @return Builder<$this>
     */
    public function scopeOpen(Builder $query): Builder
    {
        return $query->whereNull('departure_time');
    }
}

<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;

/**
 * Client SaaS : structure de soins, aide à domicile, association.
 */
class Tenant extends Model
{
    use HasUuids;
    use SoftDeletes;

    public const STATUSES = ['trial', 'active', 'suspended', 'cancelled'];

    protected $fillable = [
        'code',
        'name',
        'siret',
        'address',
        'contact_user_id',
        'plan_id',
        'status',
        'expires_on',
        'signature_required',
        'geolocation_required',
        'sms_notifications',
        'standard_start_time',
        'late_threshold_minutes',
        'min_duration_minutes',
        'payroll_target_software',
        'payroll_management_mode',
        'payroll_night_start',
        'payroll_night_end',
        'payroll_export_profile_id',
        'logo',
        'mrr',
    ];

    protected $hidden = ['api_key_hash'];

    protected function casts(): array
    {
        return [
            'expires_on' => 'date',
            'signature_required' => 'boolean',
            'geolocation_required' => 'boolean',
            'sms_notifications' => 'boolean',
            'late_threshold_minutes' => 'integer',
            'min_duration_minutes' => 'integer',
            'mrr' => 'decimal:2',
            'api_key_created_at' => 'datetime',
            'created_at' => 'datetime',
            'updated_at' => 'datetime',
            'deleted_at' => 'datetime',
        ];
    }

    /**
     * @return BelongsTo<Plan, $this>
     */
    public function plan(): BelongsTo
    {
        return $this->belongsTo(Plan::class);
    }

    /**
     * @return BelongsTo<User, $this>
     */
    public function contactUser(): BelongsTo
    {
        return $this->belongsTo(User::class, 'contact_user_id');
    }

    /**
     * @return BelongsTo<ExportProfile, $this>
     */
    public function exportProfile(): BelongsTo
    {
        return $this->belongsTo(ExportProfile::class, 'payroll_export_profile_id');
    }

    /**
     * @return HasMany<User, $this>
     */
    public function users(): HasMany
    {
        return $this->hasMany(User::class);
    }

    /**
     * @return HasMany<Beneficiary, $this>
     */
    public function beneficiaries(): HasMany
    {
        return $this->hasMany(Beneficiary::class);
    }

    /**
     * @return HasMany<PointageSession, $this>
     */
    public function pointages(): HasMany
    {
        return $this->hasMany(PointageSession::class);
    }

    /**
     * @return HasMany<TenantPayrollFile, $this>
     */
    public function payrollFiles(): HasMany
    {
        return $this->hasMany(TenantPayrollFile::class);
    }

    /**
     * @return HasMany<Subscription, $this>
     */
    public function subscriptions(): HasMany
    {
        return $this->hasMany(Subscription::class);
    }

    /**
     * @return HasMany<Invoice, $this>
     */
    public function invoices(): HasMany
    {
        return $this->hasMany(Invoice::class);
    }

    /**
     * @return HasMany<WebhookSubscription, $this>
     */
    public function webhooks(): HasMany
    {
        return $this->hasMany(WebhookSubscription::class);
    }

    /**
     * @return HasMany<ExportProfile, $this>
     */
    public function exportProfiles(): HasMany
    {
        return $this->hasMany(ExportProfile::class);
    }

    /**
     * @return HasMany<PayrollItem, $this>
     */
    public function payrollItems(): HasMany
    {
        return $this->hasMany(PayrollItem::class);
    }

    /**
     * @return HasMany<PayrollPeriod, $this>
     */
    public function payrollPeriods(): HasMany
    {
        return $this->hasMany(PayrollPeriod::class);
    }

    /**
     * @return HasMany<PayrollLine, $this>
     */
    public function payrollLines(): HasMany
    {
        return $this->hasMany(PayrollLine::class);
    }
}

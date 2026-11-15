<?php

namespace App\Models;

use App\Models\Concerns\BelongsToTenant;
use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/**
 * Tentative de livraison d'un webhook.
 *
 * La ligne porte les octets exacts du corps signé — distincts de la charge
 * utile analysable — pour qu'une nouvelle tentative réémette la même signature.
 * Re-sérialiser la charge utile changerait les octets et invaliderait le HMAC.
 */
class WebhookDelivery extends Model
{
    use BelongsToTenant, HasUuids;

    public const STATUS_PENDING = 'pending';

    public const STATUS_SUCCESS = 'success';

    public const STATUS_FAILED = 'failed';

    public const UPDATED_AT = null;

    protected $table = 'webhook_deliveries';

    protected $fillable = [
        'tenant_id',
        'webhook_subscription_id',
        'event',
        'url',
        'payload',
        'body',
        'signature',
        'status',
        'attempts',
        'status_http',
        'response',
        'error',
        'next_attempt_at',
        'last_attempt_at',
    ];

    /** Le corps signé n'a pas à circuler dans les réponses de l'API. */
    protected $hidden = ['body'];

    protected function casts(): array
    {
        return [
            'payload' => 'array',
            'status_http' => 'integer',
            'attempts' => 'integer',
            'created_at' => 'datetime',
            'next_attempt_at' => 'datetime',
            'last_attempt_at' => 'datetime',
        ];
    }

    /**
     * @return BelongsTo<WebhookSubscription, $this>
     */
    public function subscription(): BelongsTo
    {
        return $this->belongsTo(WebhookSubscription::class, 'webhook_subscription_id');
    }
}

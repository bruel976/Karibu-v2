<?php

namespace App\Models;

use App\Models\Concerns\BelongsToTenant;
use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

/**
 * Abonnement webhook d'un tenant vers un SI tiers.
 *
 * Le secret est conservé, chiffré au repos, et non haché : il sert à calculer
 * la signature HMAC que l'intégrateur vérifiera avec le même secret. Il ne
 * quitte l'API qu'une fois, à la création et à chaque rotation.
 */
class WebhookSubscription extends Model
{
    use BelongsToTenant, HasUuids;

    public const UPDATED_AT = null;

    protected $table = 'webhook_subscriptions';

    protected $fillable = ['tenant_id', 'url', 'secret', 'events', 'is_active'];

    protected $hidden = ['secret'];

    protected function casts(): array
    {
        return [
            'events' => 'array',
            'is_active' => 'boolean',
            'secret' => 'encrypted',
            'created_at' => 'datetime',
        ];
    }

    /**
     * @return HasMany<WebhookDelivery, $this>
     */
    public function deliveries(): HasMany
    {
        return $this->hasMany(WebhookDelivery::class, 'webhook_subscription_id');
    }
}

<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/**
 * Code d'invitation permettant à un utilisateur de finaliser son onboarding.
 * Seul le hash du code est conservé.
 */
class Invitation extends Model
{
    use HasUuids;

    public const UPDATED_AT = null;

    protected $table = 'invitations';

    protected $fillable = ['user_id', 'invitation_code_hash', 'expires_at'];

    protected $hidden = ['invitation_code_hash'];

    protected function casts(): array
    {
        return [
            'expires_at' => 'datetime',
            'created_at' => 'datetime',
        ];
    }

    /**
     * @return BelongsTo<User, $this>
     */
    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    /**
     * @param  Builder<$this>  $query
     * @return Builder<$this>
     */
    public function scopeValid(Builder $query): Builder
    {
        return $query->where('expires_at', '>', now());
    }
}

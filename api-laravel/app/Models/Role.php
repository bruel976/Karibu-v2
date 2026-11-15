<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Database\Eloquent\Relations\HasMany;

/**
 * Rôle de la plateforme, tel que défini par la matrice des autorisations.
 *
 * Trois rôles seulement : super_admin, tenant_admin, employee. La clé primaire
 * est l'identifiant textuel, c'est lui qui est stocké dans users.role.
 */
class Role extends Model
{
    public const SUPER_ADMIN = 'super_admin';

    public const TENANT_ADMIN = 'tenant_admin';

    public const EMPLOYEE = 'employee';

    protected $table = 'roles';

    public $incrementing = false;

    protected $keyType = 'string';

    /**
     * La table ne porte qu'un created_at rempli par défaut en base.
     */
    public $timestamps = false;

    protected $fillable = ['id', 'label', 'scope', 'level'];

    protected function casts(): array
    {
        return [
            'level' => 'integer',
            'created_at' => 'datetime',
        ];
    }

    /**
     * @return BelongsToMany<Permission, $this>
     */
    public function permissions(): BelongsToMany
    {
        return $this->belongsToMany(Permission::class, 'permission_role', 'role_id', 'permission_id')
            ->withPivot('scope');
    }

    /**
     * @return HasMany<User, $this>
     */
    public function users(): HasMany
    {
        return $this->hasMany(User::class, 'role');
    }
}

<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;

/**
 * Autorisation élémentaire. La clé primaire est le slug employé comme ability
 * dans les Gates et dans le middleware permission.
 *
 * Cette classe sert aussi de registre : la matrice complète (slugs connus,
 * ressources publiques, autorisations par rôle) est mise en cache pour éviter
 * une requête à chaque vérification de droit.
 */
class Permission extends Model
{
    public const CACHE_KEY = 'karibu.autorisations.matrice';

    protected $table = 'permissions';

    public $incrementing = false;

    protected $keyType = 'string';

    /**
     * La table ne porte qu'un created_at rempli par défaut en base.
     */
    public $timestamps = false;

    protected $fillable = ['id', 'module', 'resource', 'is_public', 'notes'];

    /**
     * Matrice mémoïsée pour la durée de la requête.
     *
     * @var array{slugs: array<string, true>, publiques: array<string, true>, roles: array<string, array<string, string>>}|null
     */
    protected static ?array $matrixMemo = null;

    protected function casts(): array
    {
        return [
            'is_public' => 'boolean',
            'created_at' => 'datetime',
        ];
    }

    /**
     * @return BelongsToMany<Role, $this>
     */
    public function roles(): BelongsToMany
    {
        return $this->belongsToMany(Role::class, 'permission_role', 'permission_id', 'role_id')
            ->withPivot('scope');
    }

    /**
     * Matrice complète, lue une seule fois puis mise en cache.
     *
     * @return array{slugs: array<string, true>, publiques: array<string, true>, roles: array<string, array<string, string>>}
     */
    public static function matrix(): array
    {
        return static::$matrixMemo ??= Cache::rememberForever(self::CACHE_KEY, function () {
            $permissions = DB::table('permissions')->get(['id', 'is_public']);

            $assignments = DB::table('permission_role')->get(['role_id', 'permission_id', 'scope']);

            $roles = [];
            foreach ($assignments as $assignment) {
                $roles[$assignment->role_id][$assignment->permission_id] = $assignment->scope;
            }

            return [
                'slugs' => $permissions->mapWithKeys(fn ($p) => [$p->id => true])->all(),
                'publiques' => $permissions->filter(fn ($p) => (bool) $p->is_public)
                    ->mapWithKeys(fn ($p) => [$p->id => true])->all(),
                'roles' => $roles,
            ];
        });
    }

    /**
     * Le slug fait-il partie de la matrice ? Sert au Gate à laisser passer les
     * abilities qui relèvent d'une Policy.
     */
    public static function isKnown(string $slug): bool
    {
        return isset(static::matrix()['slugs'][$slug]);
    }

    /**
     * Ressource ouverte sans authentification.
     */
    public static function isPublic(string $slug): bool
    {
        return isset(static::matrix()['publiques'][$slug]);
    }

    /**
     * Portée accordée à un rôle pour une autorisation, null si refusée.
     */
    public static function scopeForRole(string $roleId, string $slug): ?string
    {
        return static::matrix()['roles'][$roleId][$slug] ?? null;
    }

    /**
     * Autorisations d'un rôle, sous la forme slug => portée.
     *
     * @return array<string, string>
     */
    public static function forRole(string $roleId): array
    {
        return static::matrix()['roles'][$roleId] ?? [];
    }

    /**
     * À appeler après toute modification de la matrice (seeder, back-office).
     */
    public static function flushCache(): void
    {
        static::$matrixMemo = null;

        Cache::forget(self::CACHE_KEY);
    }
}

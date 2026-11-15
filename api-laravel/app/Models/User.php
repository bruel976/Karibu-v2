<?php

namespace App\Models;

use Database\Factories\UserFactory;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Attributes\Hidden;
use Illuminate\Database\Eloquent\Casts\Attribute;
use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Notifications\Notifiable;
use Illuminate\Support\Str;

/**
 * Utilisateur de la plateforme : super_admin, tenant_admin, tenant_manager ou employee.
 *
 * Correspond à la table users du schéma Karibu Dagoni : clé UUID générée par
 * l'application, identification par téléphone, mot de passe stocké dans
 * password_hash. Un super_admin n'a pas de tenant_id, tous les autres rôles en
 * ont un obligatoirement (contrainte chk_tenant_required).
 */
#[Fillable([
    'phone',
    'role',
    'tenant_id',
    'status',
    'last_name',
    'first_name',
    'email',
    'digitised_signature',
    'payroll_number',
    'payroll_contract_type',
    'payroll_quota_minutes',
    'payroll_quota_period',
    'payroll_establishment',
    'standard_start_time',
    'password_hash',
    'password_reset_required',
    'last_login_at',
    'fcm_token',
])]
#[Hidden(['password_hash', 'digitised_signature', 'fcm_token'])]
class User extends Authenticatable
{
    /** @use HasFactory<UserFactory> */
    use HasFactory, HasUuids, Notifiable;

    /**
     * Rôles actifs de la plateforme, conformes à la matrice des autorisations.
     */
    public const ROLES = [Role::SUPER_ADMIN, Role::TENANT_ADMIN, Role::EMPLOYEE];

    /**
     * Statuts possibles d'un utilisateur.
     */
    public const STATUSES = ['active', 'inactive', 'invited'];

    /**
     * Le schéma ne prévoit pas de colonne remember_token.
     */
    protected $rememberTokenName = '';

    /**
     * Valeurs par défaut alignées sur celles de la table.
     *
     * @var array<string, mixed>
     */
    protected $attributes = [
        'status' => 'active',
        'password_reset_required' => false,
    ];

    /**
     * Get the attributes that should be cast.
     *
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'password_hash' => 'hashed',
            'password_reset_required' => 'boolean',
            'payroll_quota_minutes' => 'integer',
            'last_login_at' => 'datetime',
        ];
    }

    /**
     * L'adresse est normalisée en minuscules et détourée : l'unicité en base et
     * la recherche d'un compte par son adresse ne doivent pas dépendre de la
     * casse saisie sur un clavier de téléphone.
     *
     * @return Attribute<string|null, string|null>
     */
    protected function email(): Attribute
    {
        return Attribute::make(
            set: fn (?string $value) => $value === null ? null : Str::lower(trim($value)),
        );
    }

    /**
     * L'adresse peut-elle réellement recevoir un message ?
     *
     * Les comptes qui n'en avaient pas au moment de la bascule en ont reçu une
     * dans le domaine .invalid, réservé par la RFC 2606 : elle satisfait la
     * contrainte d'unicité mais n'est pas routable. Le code à usage unique doit
     * alors repartir par SMS plutôt que de se perdre.
     */
    public function emailIsReachable(): bool
    {
        $email = (string) $this->email;

        return $email !== '' && ! str_ends_with($email, '.invalid');
    }

    /**
     * Le mot de passe est stocké dans password_hash, pas dans password.
     */
    public function getAuthPasswordName(): string
    {
        return 'password_hash';
    }

    /**
     * Nom complet tel qu'affiché dans le backoffice et le mobile.
     */
    public function getFullNameAttribute(): string
    {
        return trim("{$this->first_name} {$this->last_name}");
    }

    /**
     * Un super_admin opère la plateforme et n'est rattaché à aucun tenant.
     */
    public function isSuperAdmin(): bool
    {
        return $this->role === Role::SUPER_ADMIN;
    }

    /**
     * Définition du rôle. Attention : $user->role reste l'identifiant textuel,
     * c'est cette relation qui donne accès au libellé et aux autorisations.
     *
     * @return BelongsTo<Role, $this>
     */
    public function roleDetails(): BelongsTo
    {
        return $this->belongsTo(Role::class, 'role');
    }

    /**
     * L'utilisateur dispose-t-il de cette autorisation ?
     */
    public function hasPermission(string $permission): bool
    {
        return Permission::scopeForRole((string) $this->role, $permission) !== null;
    }

    /**
     * Au moins une des autorisations données.
     */
    public function hasAnyPermission(string ...$permissions): bool
    {
        foreach ($permissions as $permission) {
            if ($this->hasPermission($permission)) {
                return true;
            }
        }

        return false;
    }

    /**
     * Portée accordée pour cette autorisation : complet, propre_compte ou
     * public. Null si l'autorisation est refusée. Les contrôleurs s'appuient sur
     * propre_compte pour restreindre l'accès aux données de l'utilisateur.
     */
    public function scopeFor(string $permission): ?string
    {
        return Permission::scopeForRole((string) $this->role, $permission);
    }

    /**
     * Toutes les autorisations du rôle, sous la forme slug => portée.
     *
     * @return array<string, string>
     */
    public function permissions(): array
    {
        return Permission::forRole((string) $this->role);
    }

    /**
     * Volontairement sans le trait BelongsToTenant : son scope global appelle
     * auth()->user(), ce qui reboucle pendant la résolution du garde. Les
     * requêtes sur users sont cloisonnées explicitement par les contrôleurs.
     *
     * @return BelongsTo<Tenant, $this>
     */
    public function tenant(): BelongsTo
    {
        return $this->belongsTo(Tenant::class);
    }

    /**
     * @return HasMany<PointageSession, $this>
     */
    public function pointages(): HasMany
    {
        return $this->hasMany(PointageSession::class, 'employee_id');
    }

    /**
     * @return HasMany<PayrollLine, $this>
     */
    public function payrollLines(): HasMany
    {
        return $this->hasMany(PayrollLine::class, 'employee_id');
    }

    /**
     * @return HasMany<UserRefreshToken, $this>
     */
    public function refreshTokens(): HasMany
    {
        return $this->hasMany(UserRefreshToken::class);
    }

    /**
     * @return HasMany<Invitation, $this>
     */
    public function invitations(): HasMany
    {
        return $this->hasMany(Invitation::class);
    }

    /**
     * @return HasMany<GdprRequest, $this>
     */
    public function gdprRequests(): HasMany
    {
        return $this->hasMany(GdprRequest::class);
    }

    /**
     * Changement d'adresse en attente de confirmation, le cas échéant.
     *
     * @return HasOne<EmailChangeRequest, $this>
     */
    public function emailChangeRequest(): HasOne
    {
        return $this->hasOne(EmailChangeRequest::class, 'user_id');
    }

    /**
     * @return HasOne<UserGdprConsent, $this>
     */
    public function gdprConsent(): HasOne
    {
        return $this->hasOne(UserGdprConsent::class, 'user_id');
    }
}

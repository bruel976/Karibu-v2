<?php

namespace App\Support;

use App\Exceptions\Domain\RuleViolation;
use App\Models\Tenant;
use App\Models\User;
use Illuminate\Http\Request;

/**
 * Qui agit, et sur quel tenant.
 *
 * C'est le seul objet que la couche présentation transmet à la couche métier
 * pour la question des droits et du cloisonnement : les services ne reçoivent
 * jamais de Request, donc ne peuvent pas dépendre de HTTP.
 */
final readonly class Context
{
    public function __construct(
        public User $actor,
        public ?string $requestedTenant = null,
        /** Opérateur réel derrière une session d'usurpation, s'il y en a un. */
        public ?string $impersonatedBy = null,
    ) {}

    /**
     * Construit le contexte depuis la requête. tenantDemande est lu dans les
     * entrées, ce qui couvre la chaîne de requête comme le corps JSON : un
     * super_admin désigne ainsi sa cible aussi bien en lecture qu'en écriture.
     */
    public static function from(Request $request): self
    {
        $actor = $request->user();

        if (! $actor instanceof User) {
            // Les routes passent par le middleware permission, qui refuse déjà
            // l'anonyme : y arriver signifie une route mal déclarée.
            throw new RuleViolation('AUTHENTICATION_REQUIRED', 'Authentification requise.');
        }

        $requested = trim((string) $request->input('tenant_id', ''));

        $impersonatedBy = $request->attributes->get('impersonated_by');

        return new self(
            $actor,
            $requested === '' ? null : $requested,
            is_string($impersonatedBy) && $impersonatedBy !== '' ? $impersonatedBy : null,
        );
    }

    public function isSuperAdmin(): bool
    {
        return $this->actor->isSuperAdmin();
    }

    /**
     * Tenant sur lequel filtrer une lecture. Null signifie « tous les tenants »,
     * ce qui n'arrive que pour un super_admin n'ayant pas désigné de cible.
     */
    public function tenantForRead(): ?string
    {
        if (! $this->isSuperAdmin() && $this->actor->tenant_id !== null) {
            return (string) $this->actor->tenant_id;
        }

        return $this->isSuperAdmin() ? $this->requestedTenant : null;
    }

    /**
     * Tenant dans lequel écrire.
     *
     * Un utilisateur rattaché écrit toujours dans le sien, et un tenant_id
     * transmis est ignoré. Un super_admin n'ayant pas de tenant doit désigner
     * sa cible, et celle-ci doit exister.
     */
    public function tenantForWrite(): string
    {
        if (! $this->isSuperAdmin() && $this->actor->tenant_id !== null) {
            return (string) $this->actor->tenant_id;
        }

        if ($this->requestedTenant === null) {
            throw new RuleViolation(
                'TENANT_REQUIRED',
                'Un super administrateur doit désigner le tenant de la ressource avec tenant_id.',
            );
        }

        if (! Tenant::query()->whereKey($this->requestedTenant)->exists()) {
            throw new RuleViolation(
                'TENANT_UNKNOWN',
                'Aucun tenant ne correspond à ce tenant_id.',
                ['tenant_id' => $this->requestedTenant],
            );
        }

        return $this->requestedTenant;
    }

    /**
     * L'acteur peut-il traverser les frontières de tenant ?
     */
    public function crossesTenants(): bool
    {
        return $this->isSuperAdmin();
    }

    public function can(string $permission): bool
    {
        return $this->actor->hasPermission($permission);
    }

    /**
     * Portée accordée par la matrice : complet, propre_compte, public, ou null.
     */
    public function scopeOf(string $permission): ?string
    {
        return $this->actor->scopeFor($permission);
    }

    public function isActor(?string $userId): bool
    {
        return $userId !== null && $userId === (string) $this->actor->getKey();
    }
}

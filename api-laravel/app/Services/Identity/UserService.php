<?php

namespace App\Services\Identity;

use App\Exceptions\Domain\AccessDenied;
use App\Exceptions\Domain\Conflict;
use App\Exceptions\Domain\RuleViolation;
use App\Models\Role;
use App\Models\User;
use App\Services\Support\ResourceService;
use App\Services\Webhooks\WebhookDispatcher;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;

/**
 * Comptes d'un tenant : équipe et employés de terrain.
 *
 * Le rattachement d'un compte dépend de son rôle — un super_admin n'a pas de
 * tenant, tous les autres en ont un — donc le tenant n'est pas posé par le
 * socle mais résolu ici.
 */
class UserService extends ResourceService
{
    protected bool $tenantScoped = false;

    protected array $sortable = ['last_name', 'first_name', 'role', 'created_at', 'last_login_at'];

    protected string $defaultSort = 'last_name';

    /**
     * La liste est aussi consommée par la plateforme (super_admin), qui doit
     * voir l'entreprise de chaque compte.
     */
    protected array $listRelations = ['tenant'];

    protected string $duplicateMessage = 'Ce numéro de téléphone, cette adresse e-mail ou ce matricule est déjà utilisé.';

    public function __construct(private readonly WebhookDispatcher $webhooks) {}

    protected function model(): string
    {
        return User::class;
    }

    /**
     * users ne porte pas le trait BelongsToTenant — son scope global appellerait
     * auth()->user() pendant la résolution du garde — le cloisonnement est donc
     * posé ici.
     */
    protected function query(Context $context): Builder
    {
        $query = User::query();

        $tenant = $context->tenantForRead();

        if ($tenant !== null) {
            $query->where('tenant_id', $tenant);
        }

        return $query;
    }

    protected function applyFilters(Builder $query, Criteria $criteria, Context $context): void
    {
        foreach (['role', 'status'] as $column) {
            if ($value = $criteria->text($column)) {
                $query->where($column, $value);
            }
        }

        $this->applySearch($query, $criteria, ['last_name', 'first_name', 'phone']);
    }

    /**
     * Rôle actuel d'un compte, dont la couche présentation a besoin pour choisir
     * la politique de mot de passe applicable à une modification.
     */
    public function currentRole(Context $context, string $id): string
    {
        return (string) $this->resolve($context, $id)->role;
    }

    /**
     * Désactivation d'un compte.
     *
     * Un employé qui part garde ses pointages : les supprimer ferait disparaître
     * l'historique de terrain, et la clé étrangère RESTRICT s'y oppose de toute
     * façon. La suppression définitive reste possible séparément.
     */
    public function deactivate(Context $context, string $id): User
    {
        /** @var User $user */
        $user = $this->resolve($context, $id);

        $this->beforeDelete($context, $user);

        $user->update(['status' => 'inactive']);
        $user->refresh();

        if ($user->tenant_id !== null) {
            $this->webhooks->dispatch('employee.deactivated', (string) $user->tenant_id, [
                'employee_id' => $user->getKey(),
                'last_name' => $user->last_name,
                'first_name' => $user->first_name,
            ]);
        }

        return $user;
    }

    protected function beforeCreate(Context $context, array $data): array
    {
        $data['tenant_id'] = $this->resolveTenant(
            $context,
            (string) $data['role'],
            $data['tenant_id'] ?? null,
        );

        return $this->applyPassword($data);
    }

    protected function beforeUpdate(Context $context, Model $model, array $data): array
    {
        if (isset($data['role']) || array_key_exists('tenant_id', $data)) {
            $data['tenant_id'] = $this->resolveTenant(
                $context,
                $data['role'] ?? (string) $model->role,
                $data['tenant_id'] ?? $model->tenant_id,
            );
        }

        return $this->applyPassword($data);
    }

    protected function beforeDelete(Context $context, Model $model): void
    {
        if ($context->isActor((string) $model->getKey())) {
            throw new Conflict(
                'SELF_DELETION',
                'Vous ne pouvez pas supprimer votre propre compte.',
            );
        }
    }

    /**
     * Tenant à enregistrer, en respectant la contrainte chk_tenant_required et
     * les droits du demandeur.
     */
    private function resolveTenant(Context $context, string $role, ?string $tenantId): ?string
    {
        if (! $context->isSuperAdmin()) {
            if ($role === Role::SUPER_ADMIN) {
                throw new AccessDenied(
                    'FORBIDDEN',
                    'Seul un super administrateur peut créer un compte super_admin.',
                );
            }

            return $context->actor->tenant_id;
        }

        if ($role === Role::SUPER_ADMIN) {
            return null;
        }

        if ($tenantId === null) {
            throw new RuleViolation(
                'TENANT_REQUIRED',
                'Un rôle autre que super_admin doit être rattaché à un tenant.',
            );
        }

        return $tenantId;
    }

    /**
     * Le mot de passe est transmis en clair et haché par le cast du modèle.
     *
     * @param  array<string, mixed>  $data
     * @return array<string, mixed>
     */
    private function applyPassword(array $data): array
    {
        if (isset($data['password'])) {
            $data['password_hash'] = $data['password'];
        }

        unset($data['password']);

        return $data;
    }
}

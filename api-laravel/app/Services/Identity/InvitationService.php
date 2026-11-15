<?php

namespace App\Services\Identity;

use App\Models\Invitation;
use App\Models\User;
use App\Services\Support\ResourceService;
use App\Services\Webhooks\WebhookDispatcher;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Str;

/**
 * Codes d'invitation permettant à un compte de finaliser son onboarding.
 *
 * Le code est généré par le serveur, montré une seule fois, et seul son hash est
 * conservé : il n'y a donc pas de modification, on révoque et on recrée.
 */
class InvitationService extends ResourceService
{
    private const VALIDITY_DAYS = 7;

    protected bool $tenantScoped = false;

    protected array $sortable = ['created_at', 'expires_at'];

    protected string $defaultSort = 'created_at';

    protected array $listRelations = ['user:id,last_name,first_name,phone,tenant_id,status'];

    public function __construct(private readonly WebhookDispatcher $webhooks) {}

    protected function model(): string
    {
        return Invitation::class;
    }

    /**
     * La table n'a pas de tenant_id : le cloisonnement passe par le compte
     * invité, dont on ne voit que ceux de son tenant.
     */
    protected function query(Context $context): Builder
    {
        return Invitation::query()->whereIn('user_id', $this->visibleAccounts($context));
    }

    protected function applyFilters(Builder $query, Criteria $criteria, Context $context): void
    {
        if ($criteria->flag('valides')) {
            $query->valid();
        }
    }

    /**
     * Émet une invitation et renvoie le code en clair, la seule fois où il est
     * visible.
     *
     * @return array<string, mixed>
     */
    public function issue(Context $context, string $userId, ?int $validityDays = null): array
    {
        // Le compte visé est cherché parmi ceux que le demandeur peut voir :
        // inviter le compte d'un autre tenant est ainsi introuvable, pas interdit.
        $target = $this->visibleAccounts($context)->findOrFail($userId);

        $code = Str::upper(Str::random(8));

        $invitation = Invitation::create([
            'user_id' => $target->getKey(),
            'invitation_code_hash' => hash('sha256', $code),
            'expires_at' => now()->addDays($validityDays ?? self::VALIDITY_DAYS),
        ]);

        if ($target->tenant_id !== null) {
            $this->webhooks->dispatch('employee.invited', (string) $target->tenant_id, [
                'employee_id' => $target->getKey(),
                'last_name' => $target->last_name,
                'first_name' => $target->first_name,
                'phone' => $target->phone,
            ]);
        }

        return $invitation->toArray() + ['invitation_code' => $code];
    }

    /**
     * @return Builder<User>
     */
    private function visibleAccounts(Context $context): Builder
    {
        $query = User::query();

        $tenant = $context->tenantForRead();

        if ($tenant !== null) {
            $query->where('tenant_id', $tenant);
        }

        return $query;
    }
}

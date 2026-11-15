<?php

namespace App\Services\Billing;

use App\Exceptions\Domain\Conflict;
use App\Exceptions\Domain\NotFound;
use App\Models\Plan;
use App\Models\Subscription;
use App\Models\Tenant;
use App\Services\Auth\AuditLogger;
use App\Services\Support\ResourceService;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Collection;

/**
 * Abonnements d'un tenant à un forfait.
 */
class SubscriptionService extends ResourceService
{
    protected array $sortable = ['starts_on', 'ends_on', 'status'];

    protected string $defaultSort = 'starts_on';

    protected array $listRelations = ['plan'];

    protected array $detailRelations = ['plan'];

    /**
     * Statuts qu'un abonnement peut encore quitter : les transitions ne partent
     * jamais d'un abonnement résilié.
     */
    private const VIVANTS = ['active', 'suspended', 'expired'];

    public function __construct(private readonly AuditLogger $audit) {}

    protected function model(): string
    {
        return Subscription::class;
    }

    /**
     * Souscrire fige le prix du moment sur le tenant.
     *
     * @param  array<string, mixed>  $data
     */
    public function create(Context $context, array $data): Subscription
    {
        /** @var Subscription $subscription */
        $subscription = parent::create($context, $data);

        $this->snapshotMrr((string) $subscription->tenant_id, (string) $subscription->plan_id);

        return $subscription;
    }

    /**
     * Abonnement courant d'un tenant : le plus récent qui ne soit pas résilié.
     */
    public function forTenant(Context $context, string $tenantId): Subscription
    {
        $subscription = Subscription::query()
            ->withoutGlobalScope('tenant')
            ->with('plan')
            ->where('tenant_id', $tenantId)
            ->whereIn('status', self::VIVANTS)
            ->orderByDesc('created_at')
            ->first();

        if ($subscription === null) {
            throw new NotFound('SUBSCRIPTION_NOT_FOUND', 'Ce tenant n\'a pas d\'abonnement en cours.');
        }

        return $subscription;
    }

    /**
     * Changement de forfait. Le MRR du tenant suit aussitôt.
     */
    public function changePlan(Context $context, string $tenantId, string $planId): Subscription
    {
        $subscription = $this->forTenant($context, $tenantId);

        if ((string) $subscription->plan_id === $planId) {
            throw new Conflict('SAME_PLAN', 'Ce tenant est déjà sur ce forfait.');
        }

        $subscription->update(['plan_id' => $planId]);

        $this->snapshotMrr($tenantId, $planId);
        $this->trace($context, 'subscription.plan_changed', $subscription);

        return $subscription->refresh()->load('plan');
    }

    /**
     * Renouvellement : la durée s'ajoute à la fin en cours si elle est encore
     * devant, sinon à aujourd'hui — renouveler un abonnement expiré ne doit pas
     * offrir la période écoulée.
     */
    public function renew(Context $context, string $tenantId, int $days): Subscription
    {
        $subscription = $this->forTenant($context, $tenantId);

        $base = $subscription->ends_on !== null && $subscription->ends_on->isFuture()
            ? $subscription->ends_on->copy()
            : now();

        $subscription->update([
            'ends_on' => $base->addDays($days)->toDateString(),
            'status' => 'active',
        ]);

        // L'échéance du tenant suit celle de son abonnement.
        Tenant::query()->whereKey($tenantId)->update(['expires_on' => $subscription->ends_on]);

        $this->trace($context, 'subscription.renewed', $subscription);

        return $subscription->refresh()->load('plan');
    }

    public function suspend(Context $context, string $tenantId): Subscription
    {
        $subscription = $this->forTenant($context, $tenantId);

        if ($subscription->status === 'suspended') {
            throw new Conflict('ALREADY_SUSPENDED', 'Cet abonnement est déjà suspendu.');
        }

        $subscription->update(['status' => 'suspended']);

        // Le MRR du tenant n'est pas touché : c'est l'instantané de son
        // engagement. Un abonnement suspendu sort simplement des agrégats.
        $this->trace($context, 'subscription.suspended', $subscription);

        return $subscription->refresh()->load('plan');
    }

    public function reactivate(Context $context, string $tenantId): Subscription
    {
        $subscription = $this->forTenant($context, $tenantId);

        if ($subscription->status === 'active') {
            throw new Conflict('ALREADY_ACTIVE', 'Cet abonnement est déjà actif.');
        }

        $subscription->update(['status' => 'active']);

        $this->trace($context, 'subscription.reactivated', $subscription);

        return $subscription->refresh()->load('plan');
    }

    /**
     * Abonnements dont l'échéance tombe dans les jours qui viennent : de quoi
     * relancer avant la coupure.
     */
    public function expiring(int $days = 30): Collection
    {
        return Subscription::query()
            ->withoutGlobalScope('tenant')
            ->with(['plan', 'tenant:id,name,code,status'])
            ->where('status', 'active')
            ->whereNotNull('ends_on')
            ->whereBetween('ends_on', [now()->toDateString(), now()->addDays($days)->toDateString()])
            ->orderBy('ends_on')
            ->get();
    }

    /**
     * Statistiques d'abonnement de la plateforme.
     *
     * Le MRR est calculé en joignant le forfait : mon schéma ne fige pas le prix
     * sur l'abonnement, il reflète donc toujours la grille en vigueur.
     *
     * @return array<string, mixed>
     */
    public function stats(): array
    {
        $parStatut = Subscription::query()->withoutGlobalScope('tenant')
            ->selectRaw('status, COUNT(*) as total')
            ->groupBy('status')
            ->pluck('total', 'status');

        $parForfait = Subscription::query()->withoutGlobalScope('tenant')
            ->join('plans', 'plans.id', '=', 'subscriptions.plan_id')
            ->join('tenants', 'tenants.id', '=', 'subscriptions.tenant_id')
            ->where('subscriptions.status', 'active')
            ->selectRaw('plans.id as plan_id, plans.name as plan, COUNT(*) as subscribers, SUM(tenants.mrr) as mrr')
            ->groupBy('plans.id', 'plans.name')
            ->orderByDesc('mrr')
            ->get()
            ->map(fn ($row) => [
                'plan_id' => $row->plan_id,
                'plan' => $row->plan,
                'subscribers' => (int) $row->subscribers,
                'mrr' => number_format((float) $row->mrr, 2, '.', ''),
            ])
            ->all();

        $mrr = array_sum(array_map('floatval', array_column($parForfait, 'mrr')));

        return [
            'mrr' => number_format($mrr, 2, '.', ''),
            'arr' => number_format($mrr * 12, 2, '.', ''),
            'par_statut' => [
                'active' => (int) ($parStatut['active'] ?? 0),
                'suspended' => (int) ($parStatut['suspended'] ?? 0),
                'expired' => (int) ($parStatut['expired'] ?? 0),
                'terminated' => (int) ($parStatut['terminated'] ?? 0),
            ],
            'par_forfait' => $parForfait,
            'expiring_30_jours' => $this->expiring(30)->count(),
        ];
    }

    /**
     * Fige le prix du forfait sur le tenant.
     *
     * Le MRR est un instantané de l'engagement commercial, pris à la
     * souscription et au changement de forfait, et jamais recalculé à la
     * lecture : les agrégats reconstituent le chiffre d'affaires des mois
     * passés, qu'une révision tarifaire ne doit pas déplacer rétroactivement.
     */
    private function snapshotMrr(string $tenantId, string $planId): void
    {
        $prix = Plan::query()->whereKey($planId)->value('monthly_price');

        Tenant::query()->whereKey($tenantId)->update(['mrr' => $prix === null ? 0 : (float) $prix]);
    }

    private function trace(Context $context, string $action, Subscription $subscription): void
    {
        $this->audit->record(
            $action,
            $context->actor,
            null,
            'subscription',
            (string) $subscription->getKey(),
            $context->impersonatedBy,
        );
    }

    protected function applyFilters(Builder $query, Criteria $criteria, Context $context): void
    {
        if ($period = $criteria->text('status')) {
            $query->where('status', $period);
        }
    }
}

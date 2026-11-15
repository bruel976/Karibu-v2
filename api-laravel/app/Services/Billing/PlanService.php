<?php

namespace App\Services\Billing;

use App\Models\Plan;
use App\Services\Support\ResourceService;
use App\Support\Context;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Collection;

/**
 * Grille tarifaire de la plateforme.
 *
 * Seul le super_admin écrit ; les autres rôles ne voient que les forfaits
 * actifs, un palier retiré de la vente n'ayant pas à leur être proposé.
 */
class PlanService extends ResourceService
{
    protected bool $tenantScoped = false;

    protected array $sortable = ['id', 'name', 'monthly_price', 'created_at'];

    protected string $defaultSort = 'monthly_price';

    protected function model(): string
    {
        return Plan::class;
    }

    protected function query(Context $context): Builder
    {
        $query = Plan::query();

        if (! $context->isSuperAdmin()) {
            $query->active();
        }

        return $query;
    }

    /**
     * Grille publique, servie sans authentification : elle ne montre que les
     * paliers actifs et les seuls champs nécessaires à une page tarifaire.
     */
    public function publicPlans(): Collection
    {
        return Plan::query()
            ->active()
            ->orderBy('monthly_price')
            ->get(['id', 'name', 'monthly_price', 'description']);
    }

    /**
     * Fiche d'un forfait, accompagnée des options qu'il inclut.
     *
     * @return array<string, mixed>
     */
    public function detailWithOptions(Context $context, string $id): array
    {
        /** @var Plan $plan */
        $plan = $this->resolve($context, $id);

        return $plan->toArray() + ['options' => $plan->optionSlugs()];
    }
}

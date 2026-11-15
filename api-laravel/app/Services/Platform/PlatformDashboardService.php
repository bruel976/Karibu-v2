<?php

namespace App\Services\Platform;

use App\Models\Plan;
use App\Models\PointageSession;
use App\Models\Subscription;
use App\Models\Tenant;
use App\Models\User;
use App\Services\Pointages\PointageService;
use Illuminate\Support\Carbon;

/**
 * Vues d'ensemble de la plateforme, pour le super_admin.
 *
 * Ces agrégats traversent volontairement les tenants : ils ne sont atteignables
 * que par les autorisations admin.dashboard et admin.subscriptions.manage, que
 * la matrice réserve au super_admin. Les scopes globaux sont donc levés
 * explicitement plutôt que subis.
 */
class PlatformDashboardService
{
    /**
     * @return array<string, mixed>
     */
    public function overview(): array
    {
        $now = now()->setTimezone(PointageService::TIMEZONE);
        $today = $now->toDateString();
        $month = $now->format('Y-m');
        $mrr = $this->mrrTotal();
        $previousMrr = $this->mrrForMonth($now->copy()->subMonthNoOverflow()->startOfMonth());

        return [
            'tenants' => [
                'total' => Tenant::query()->count(),
                'active' => Tenant::query()->where('status', 'active')->count(),
                'trial' => Tenant::query()->where('status', 'trial')->count(),
                'suspended' => Tenant::query()->where('status', 'suspended')->count(),
            ],
            'users' => User::query()->count(),
            'pointages_today' => PointageSession::query()->withoutGlobalScope('tenant')
                ->whereDate('date', $today)->count(),
            'active_subscriptions' => Subscription::query()->withoutGlobalScope('tenant')
                ->where('status', 'active')->count(),
            'available_plans' => Plan::query()->where('is_active', true)->count(),
            'new_tenants_this_month' => Tenant::query()
                ->whereRaw('DATE_FORMAT(`created_at`, \'%Y-%m\') = ?', [$month])->count(),
            'mrr' => $this->money($mrr),
            'arr' => $this->money($mrr * 12),
            'mrr_growth' => $previousMrr === 0.0 ? null : round(($mrr - $previousMrr) * 100 / $previousMrr, 1),
        ];
    }

    /**
     * Revenu récurrent, calculé sur les abonnements actifs et le prix courant de
     * leur forfait.
     *
     * @return array<string, mixed>
     */
    public function mrr(): array
    {
        $mrr = $this->mrrTotal();
        $abonnes = Subscription::query()->withoutGlobalScope('tenant')->where('status', 'active')->count();
        $history = $this->mrrHistory();
        $previousMrr = count($history) >= 2 ? $history[count($history) - 2]['mrr'] : 0.0;

        return [
            'mrr' => $this->money($mrr),
            'arr' => $this->money($mrr * 12),
            'active_subscriptions' => $abonnes,
            'average_per_tenant' => $this->money($abonnes === 0 ? 0 : $mrr / $abonnes),
            'previous_mrr' => $this->money($previousMrr),
            'growth' => $previousMrr === 0.0 ? null : round(($mrr - $previousMrr) * 100 / $previousMrr, 1),
            'history' => $history,
        ];
    }

    /**
     * Répartition des tenants par forfait, avec la part de chacun.
     *
     * @return array<string, mixed>
     */
    public function planDistribution(): array
    {
        $lignes = Subscription::query()
            ->withoutGlobalScope('tenant')
            ->join('plans', 'plans.id', '=', 'subscriptions.plan_id')
            ->where('subscriptions.status', 'active')
            ->join('tenants', 'tenants.id', '=', 'subscriptions.tenant_id')
            ->selectRaw('plans.id as plan_id, plans.name as plan, SUM(tenants.mrr) as mrr, COUNT(*) as tenants')
            ->groupBy('plans.id', 'plans.name')
            ->orderByDesc('tenants')
            ->get();

        $total = (int) $lignes->sum('tenants');

        return [
            'total' => $total,
            'distribution' => $lignes->map(fn ($row) => [
                'plan_id' => $row->plan_id,
                'plan' => $row->plan,
                'tenants' => (int) $row->tenants,
                'share' => $total === 0 ? 0.0 : round((int) $row->tenants * 100 / $total, 1),
                'mrr' => $this->money((float) $row->mrr),
            ])->all(),
        ];
    }

    /**
     * L'argent est rendu comme les modèles le sérialisent : une chaîne à deux
     * décimales. Un client n'a ainsi qu'une forme à traiter.
     */
    private function money(float $montant): string
    {
        return number_format($montant, 2, '.', '');
    }

    /**
     * Somme des instantanés de MRR des tenants dont l'abonnement est actif.
     *
     * On lit tenants.mrr, figé à la souscription, et non le prix courant du
     * forfait : recalculer ferait bouger le chiffre d'affaires des mois passés à
     * chaque révision tarifaire.
     */
    private function mrrTotal(): float
    {
        return round((float) Tenant::query()
            ->whereIn('id', Subscription::query()
                ->withoutGlobalScope('tenant')
                ->where('status', 'active')
                ->select('tenant_id'))
            ->sum('mrr'), 2);
    }

    /**
     * MRR reconstitué pour un mois donné : somme des instantanés tenants.mrr
     * des abonnements couvrant ce mois (starts_on/ends_on), sans se fier au
     * statut courant qui ne décrit que le présent.
     */
    private function mrrForMonth(Carbon $monthStart): float
    {
        $monthEnd = $monthStart->copy()->endOfMonth();

        return round((float) Tenant::query()
            ->join('subscriptions', 'subscriptions.tenant_id', '=', 'tenants.id')
            ->where('subscriptions.starts_on', '<=', $monthEnd->toDateString())
            ->where(function ($query) use ($monthStart) {
                $query->whereNull('subscriptions.ends_on')
                    ->orWhere('subscriptions.ends_on', '>=', $monthStart->toDateString());
            })
            ->sum('tenants.mrr'), 2);
    }

    /**
     * Historique du MRR des derniers mois, du plus ancien au plus récent,
     * étiqueté en français court ("janv.", "févr."…) pour affichage immédiat.
     *
     * @return list<array{month: string, mrr: float}>
     */
    private function mrrHistory(int $months = 7): array
    {
        $history = [];
        $now = now()->setTimezone(PointageService::TIMEZONE)->startOfMonth();

        for ($i = $months - 1; $i >= 0; $i--) {
            $monthStart = $now->copy()->subMonthsNoOverflow($i);
            $history[] = [
                'month' => ucfirst($monthStart->locale('fr')->translatedFormat('M')),
                'mrr' => $this->mrrForMonth($monthStart),
            ];
        }

        return $history;
    }
}

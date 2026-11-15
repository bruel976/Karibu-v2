<?php

namespace App\Services\Billing;

use App\Models\Plan;
use App\Support\Context;
use Illuminate\Support\Facades\DB;

/**
 * Options incluses dans un forfait.
 *
 * forfait_options a une clé primaire composée : Eloquent s'y prête mal, le
 * service passe donc par le constructeur de requêtes. Il reste le seul endroit
 * qui touche cette table.
 */
class PlanOptionService
{
    public function __construct(private readonly PlanService $plans) {}

    /**
     * @return list<string>
     */
    public function options(Context $context, string $planId): array
    {
        return $this->plan($context, $planId)->optionSlugs();
    }

    /**
     * @return list<string>
     */
    public function add(Context $context, string $planId, string $optionSlug): array
    {
        $plan = $this->plan($context, $planId);

        DB::table('plan_options')->insertOrIgnore([
            'plan_id' => $plan->getKey(),
            'option_slug' => $optionSlug,
        ]);

        return $plan->optionSlugs();
    }

    /**
     * Remplace la liste complète des options du forfait.
     *
     * @param  list<string>  $options
     * @return list<string>
     */
    public function replace(Context $context, string $planId, array $options): array
    {
        $plan = $this->plan($context, $planId);

        DB::transaction(function () use ($plan, $options): void {
            DB::table('plan_options')->where('plan_id', $plan->getKey())->delete();

            $lines = collect($options)->unique()
                ->map(fn (string $slug) => ['plan_id' => $plan->getKey(), 'option_slug' => $slug])
                ->all();

            if ($lines !== []) {
                DB::table('plan_options')->insert($lines);
            }
        });

        return $plan->optionSlugs();
    }

    public function remove(Context $context, string $planId, string $optionSlug): void
    {
        DB::table('plan_options')
            ->where('plan_id', $this->plan($context, $planId)->getKey())
            ->where('option_slug', $optionSlug)
            ->delete();
    }

    private function plan(Context $context, string $planId): Plan
    {
        /** @var Plan $plan */
        $plan = $this->plans->find($context, $planId);

        return $plan;
    }
}

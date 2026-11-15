<?php

namespace App\Services\Tenants;

use App\Models\Tenant;
use Illuminate\Support\Facades\DB;

/**
 * Disponibilité d'une option pour un tenant.
 *
 * Deux niveaux, et l'ordre compte : le forfait ACCORDE l'option, le tenant peut
 * la DÉSACTIVER. Un tenant ne peut donc jamais s'accorder ce que son forfait ne
 * comprend pas, mais il peut refuser ce qu'il paie — un client qui ne veut pas
 * de géolocalisation la coupe sans changer de forfait.
 *
 * platform_options n'entre pas dans la décision : c'est le catalogue commercial,
 * il sert à nommer et décrire les options, et PlanOptionService s'assure qu'un
 * forfait ne porte que des slugs qui y figurent.
 */
class OptionAvailability
{
    public function isAvailable(string $tenantId, string $slug): bool
    {
        $tenant = Tenant::query()->find($tenantId, ['id', 'plan_id']);

        if ($tenant === null) {
            return false;
        }

        $granted = DB::table('plan_options')
            ->where('plan_id', $tenant->plan_id)
            ->where('option_slug', $slug)
            ->exists();

        if (! $granted) {
            return false;
        }

        return ! DB::table('tenant_disabled_options')
            ->where('tenant_id', $tenantId)
            ->where('option_slug', $slug)
            ->exists();
    }
}

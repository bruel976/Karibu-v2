<?php

namespace App\Console\Commands;

use App\Models\Tenant;
use App\Services\Tenants\TenantAnonymizer;
use Illuminate\Console\Command;

/**
 * Purge RGPD des clients sortis du portefeuille : anonymise les tenants
 * soft-deleted depuis au moins le délai légal de conservation demandé.
 *
 * L'anonymisation est déterministe : repasser sur un tenant déjà purgé
 * réécrit les mêmes valeurs et ne se heurte à aucune contrainte d'unicité,
 * la commande reste donc sûre à relancer.
 */
class AnonymizeTrashedTenants extends Command
{
    protected $signature = 'tenants:anonymize-trashed {--days=730 : délai en jours après la sortie du portefeuille}';

    protected $description = 'Anonymise les données personnelles des tenants supprimés depuis au moins le délai légal';

    public function handle(TenantAnonymizer $anonymizer): int
    {
        $days = max(0, (int) $this->option('days'));

        $tenants = Tenant::onlyTrashed()
            ->where('deleted_at', '<=', now()->subDays($days))
            ->get();

        foreach ($tenants as $tenant) {
            $anonymizer->anonymize($tenant);
            $this->line("Anonymisé : {$tenant->code} ({$tenant->name})");
        }

        $this->info("Tenants anonymisés : {$tenants->count()} (délai : {$days} jours)");

        return self::SUCCESS;
    }
}

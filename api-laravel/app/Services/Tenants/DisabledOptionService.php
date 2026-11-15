<?php

namespace App\Services\Tenants;

use App\Support\Context;
use Illuminate\Support\Facades\DB;

/**
 * Options désactivées au niveau d'un tenant.
 *
 * tenant_disabled_options a une clé primaire composée : le service passe par le
 * constructeur de requêtes, et reste le seul endroit qui touche cette table. Le
 * tenant est résolu comme pour toute ressource cloisonnée, y compris le refus
 * d'un tenant_id qui ne correspond à rien — il partait sinon en violation de
 * clé étrangère.
 */
class DisabledOptionService
{
    /**
     * @return list<string>
     */
    public function options(Context $context): array
    {
        return $this->listFor($context->tenantForWrite());
    }

    /**
     * @return list<string>
     */
    public function disable(Context $context, string $optionSlug): array
    {
        $tenantId = $context->tenantForWrite();

        DB::table('tenant_disabled_options')->insertOrIgnore([
            'tenant_id' => $tenantId,
            'option_slug' => $optionSlug,
        ]);

        return $this->listFor($tenantId);
    }

    /**
     * Remplace la liste complète des options désactivées.
     *
     * @param  list<string>  $options
     * @return list<string>
     */
    public function replace(Context $context, array $options): array
    {
        $tenantId = $context->tenantForWrite();

        DB::transaction(function () use ($tenantId, $options): void {
            DB::table('tenant_disabled_options')->where('tenant_id', $tenantId)->delete();

            $lines = collect($options)->unique()
                ->map(fn (string $slug) => ['tenant_id' => $tenantId, 'option_slug' => $slug])
                ->all();

            if ($lines !== []) {
                DB::table('tenant_disabled_options')->insert($lines);
            }
        });

        return $this->listFor($tenantId);
    }

    public function enable(Context $context, string $optionSlug): void
    {
        DB::table('tenant_disabled_options')
            ->where('tenant_id', $context->tenantForWrite())
            ->where('option_slug', $optionSlug)
            ->delete();
    }

    /**
     * @return list<string>
     */
    private function listFor(string $tenantId): array
    {
        return DB::table('tenant_disabled_options')
            ->where('tenant_id', $tenantId)
            ->orderBy('option_slug')
            ->pluck('option_slug')
            ->all();
    }
}

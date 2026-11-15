<?php

namespace App\Services\Tenants;

use App\Models\Beneficiary;
use App\Models\PointageSession;
use App\Models\Tenant;
use App\Models\User;
use App\Services\Auth\AuditLogger;
use App\Services\Platform\GdprExecutor;
use App\Services\Webhooks\WebhookDispatcher;
use Illuminate\Support\Facades\DB;

/**
 * Purge RGPD d'un client : anonymisation, pas suppression de ligne.
 *
 * Un client qui part laisse derrière lui des pointages signés, des lignes de
 * paie et des factures : ce sont les pièces d'une activité déclarée, que
 * l'employeur doit conserver (factures dix ans, paie et temps de travail cinq
 * ans). Effacer les lignes les emporterait avec elles — et les clés
 * étrangères RESTRICT s'y opposent de toute façon. On retire donc l'identité
 * partout où elle apparaît et on garde les faits.
 *
 * Le traitement s'appuie sur l'anonymisation de compte du GdprExecutor, déjà
 * validée par les demandes RGPD individuelles : mêmes marqueurs déterministes,
 * mêmes coupures d'accès (jetons, invitations), même recollage du nom dans les
 * pointages.
 */
class TenantAnonymizer
{
    public function __construct(
        private readonly GdprExecutor $gdpr,
        private readonly AuditLogger $audit,
        private readonly WebhookDispatcher $webhooks,
    ) {}

    /**
     * Anonymise toutes les données personnelles d'un tenant. Réversible en
     * rien : la suppression physique ne viendra que des tables en cascade,
     * après ce traitement.
     */
    public function anonymize(Tenant $tenant): void
    {
        DB::transaction(function () use ($tenant) {
            $tenant->users()->get()->each(
                fn (User $user) => $this->gdpr->anonymizeUser($user),
            );

            $tenant->beneficiaries()->get()->each(
                fn (Beneficiary $beneficiary) => $this->anonymizeBeneficiary($beneficiary),
            );

            // Les noms de bénéficiaires recopiés dans les pointages sont une
            // donnée identifiante ; le pointage reste, ainsi que les
            // signatures, pièces d'une prestation réellement délivrée.
            PointageSession::query()
                ->allTenants()
                ->where('tenant_id', $tenant->getKey())
                ->whereNotNull('beneficiary_id')
                ->update([
                    'arrival_beneficiary_name' => GdprExecutor::REDACTED,
                    'departure_beneficiary_name' => GdprExecutor::REDACTED,
                ]);
        });

        $this->audit->record('tenant.anonymized', null, null, 'tenants', (string) $tenant->getKey());

        $this->webhooks->dispatch('tenant.anonymized', (string) $tenant->getKey(), [
            'code' => $tenant->code,
            'name' => $tenant->name,
        ]);
    }

    /**
     * L'identité du bénéficiaire part, les faits de la prise en charge
     * restent. Le téléphone prend un marqueur dérivé de l'identifiant,
     * déterministe, comme pour les comptes.
     */
    private function anonymizeBeneficiary(Beneficiary $beneficiary): void
    {
        $hex = str_replace('-', '', (string) $beneficiary->getKey());

        $beneficiary->forceFill([
            'last_name' => GdprExecutor::REDACTED,
            'first_name' => GdprExecutor::REDACTED,
            'address' => null,
            'phone' => '0'.mb_substr($hex, -29),
            'notes' => null,
            'reference_signature' => null,
            'status' => 'inactive',
        ])->save();
    }
}

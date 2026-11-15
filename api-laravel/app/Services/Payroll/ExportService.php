<?php

namespace App\Services\Payroll;

use App\Exceptions\Domain\Conflict;
use App\Exceptions\Domain\NotFound;
use App\Models\ExportProfile;
use App\Models\PayrollItemMapping;
use App\Models\PayrollLine;
use App\Models\Tenant;
use App\Services\Payroll\Export\ExportEngine;
use App\Services\Payroll\Export\ExportProfileSpec;
use App\Services\Payroll\Export\ExportRow;
use App\Services\Webhooks\WebhookDispatcher;
use App\Support\Context;

/**
 * Export des lignes de paie figées vers le fichier du logiciel cible.
 *
 * Ce service résout le profil, les lignes et les mappings ; le rendu lui-même
 * est dans ExportEngine, testable sans base.
 */
class ExportService
{
    private const MIME = [
        'csv' => 'text/csv',
        'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'fixed_width' => 'text/plain',
    ];

    private const EXTENSION = ['csv' => 'csv', 'xlsx' => 'xlsx', 'fixed_width' => 'txt'];

    public function __construct(
        private readonly ExportEngine $engine,
        private readonly WebhookDispatcher $webhooks,
    ) {}

    /**
     * @return array<string, mixed>
     */
    public function generate(Context $context, string $period, ?string $profileId = null): array
    {
        $tenantId = $context->tenantForWrite();
        $tenant = Tenant::query()->findOrFail($tenantId);

        $spec = $this->spec($tenantId, $tenant, $profileId);
        $rows = $this->rows($tenantId, $period);

        if ($rows === []) {
            throw new Conflict(
                'NO_PAYROLL_LINES',
                "Aucune ligne de paie n'est figée pour {$period} : générez la ventilation d'abord.",
            );
        }

        $result = $this->engine->render($rows, $spec, $this->mappings($tenantId, $spec->targetSoftware));

        // Contrôles avant remise du fichier : ce sont des avertissements, pas des
        // refus. Un cabinet préfère un fichier complet à corriger qu'un export
        // bloqué à cause d'un matricule manquant.
        $warnings = $result['warnings'];
        $withoutNumber = count(array_filter($rows, fn (ExportRow $row) => $row->payrollNumber === null));
        $withoutFile = count(array_filter($rows, fn (ExportRow $row) => $row->payrollFile === null));

        if ($withoutNumber > 0) {
            $warnings[] = "{$withoutNumber} ligne(s) sans matricule";
        }

        if ($withoutFile > 0) {
            $warnings[] = "{$withoutFile} ligne(s) sans dossier de paie";
        }

        $extension = self::EXTENSION[$spec->format] ?? 'txt';

        $filename = "export_{$spec->targetSoftware}_{$period}.{$extension}";

        // Signale qu'un export est disponible. Le figeage n'empêche pas de
        // réexporter une période validée : l'évènement peut donc se répéter, et
        // c'est au SI destinataire d'être idempotent sur (période, logiciel).
        $this->webhooks->dispatch('export.ready', $tenantId, [
            'period' => $period,
            'target_software' => $spec->targetSoftware,
            'lines' => count($rows),
            'filename' => $filename,
        ]);

        return [
            'filename' => $filename,
            'mime_type' => self::MIME[$spec->format] ?? 'application/octet-stream',
            'content_base64' => base64_encode($result['content']),
            'lines' => count($rows),
            'target_software' => $spec->targetSoftware,
            'warnings' => $warnings,
        ];
    }

    /**
     * Profil à appliquer : celui demandé, sinon celui du tenant, sinon le modèle
     * CSV générique — un export doit toujours être possible.
     */
    private function spec(string $tenantId, Tenant $tenant, ?string $profileId): ExportProfileSpec
    {
        $software = $tenant->payroll_target_software ?: 'generic';

        $profile = null;

        if ($profileId !== null) {
            $profile = ExportProfile::query()->withoutGlobalScope('tenant')
                ->where('tenant_id', $tenantId)
                ->find($profileId);

            if ($profile === null) {
                throw new NotFound('EXPORT_PROFILE_NOT_FOUND', "Ce profil d'export est introuvable.");
            }
        } elseif ($tenant->payroll_export_profile_id !== null) {
            $profile = ExportProfile::query()->withoutGlobalScope('tenant')
                ->where('tenant_id', $tenantId)
                ->find($tenant->payroll_export_profile_id);
        }

        if ($profile !== null) {
            return new ExportProfileSpec(
                format: (string) $profile->format,
                targetSoftware: $software,
                columns: $profile->column_mapping ?? $this->defaultColumns(),
                encoding: $profile->encoding ?: 'utf-8',
                separator: $profile->separator ?: ';',
                decimalSeparator: $profile->decimal_separator ?: ',',
                decimalPlaces: $profile->decimal_places ?? 2,
                includeHeader: (bool) $profile->include_header,
            );
        }

        return $this->fromTemplate($software);
    }

    /**
     * Modèle de configuration correspondant au logiciel cible, à défaut le CSV
     * générique.
     */
    private function fromTemplate(string $software): ExportProfileSpec
    {
        $templates = config('payroll.export_templates', []);
        $template = collect($templates)->firstWhere('target_software', $software)
            ?? collect($templates)->firstWhere('id', 'generic_csv');

        if ($template === null) {
            throw new NotFound('EXPORT_PROFILE_NOT_FOUND', "Aucun profil d'export disponible.");
        }

        return new ExportProfileSpec(
            format: $template['format'],
            targetSoftware: $software,
            columns: $template['columns'],
            encoding: $template['encoding'],
            separator: $template['separator'],
            decimalSeparator: $template['decimal_separator'],
            decimalPlaces: $template['decimal_places'],
            includeHeader: $template['include_header'],
        );
    }

    /**
     * @return list<array<string, mixed>>
     */
    private function defaultColumns(): array
    {
        return collect(config('payroll.export_templates', []))->firstWhere('id', 'generic_csv')['columns'] ?? [];
    }

    /**
     * @return list<ExportRow>
     */
    private function rows(string $tenantId, string $period): array
    {
        return PayrollLine::query()->withoutGlobalScope('tenant')
            ->where('tenant_id', $tenantId)
            ->where('period', $period)
            ->orderBy('payroll_number')
            ->orderBy('canonical_code')
            ->get()
            ->map(fn (PayrollLine $line) => new ExportRow(
                payrollNumber: $line->payroll_number,
                payrollFile: $line->payroll_file,
                establishment: $line->establishment,
                period: (string) $line->period,
                canonicalCode: (string) $line->canonical_code,
                quantityMinutes: (int) $line->quantity_minutes,
                unit: (string) $line->unit,
            ))
            ->all();
    }

    /**
     * Correspondance code canonique => code du logiciel cible.
     *
     * Le code canonique vit sur la rubrique, le mapping ne porte que sa clé : la
     * jointure est donc nécessaire. Seules les rubriques actives comptent.
     *
     * @return array<string, string>
     */
    private function mappings(string $tenantId, string $software): array
    {
        return PayrollItemMapping::query()->withoutGlobalScope('tenant')
            ->join('payroll_items', 'payroll_items.id', '=', 'payroll_item_mappings.payroll_item_id')
            ->where('payroll_item_mappings.tenant_id', $tenantId)
            ->where('payroll_item_mappings.target_software', $software)
            ->where('payroll_items.is_active', true)
            ->pluck('payroll_item_mappings.target_code', 'payroll_items.code')
            ->all();
    }
}

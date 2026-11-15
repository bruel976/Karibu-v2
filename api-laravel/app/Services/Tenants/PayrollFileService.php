<?php

namespace App\Services\Tenants;

use App\Models\TenantPayrollFile;
use App\Services\Support\ResourceService;

/**
 * Dossiers de paie d'un tenant : ses entités juridiques.
 */
class PayrollFileService extends ResourceService
{
    protected array $sortable = ['number'];

    protected string $defaultSort = 'number';

    protected string $duplicateMessage = 'Ce numéro de dossier existe déjà pour ce tenant.';

    protected function model(): string
    {
        return TenantPayrollFile::class;
    }
}

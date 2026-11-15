<?php

namespace App\Services\Payroll;

use App\Models\ExportProfile;
use App\Services\Support\ResourceService;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Database\Eloquent\Builder;

/**
 * Profils d'export de paie : format, encodage, séparateurs, mapping.
 */
class ExportProfileService extends ResourceService
{
    protected array $sortable = ['name', 'format', 'created_at'];

    protected string $defaultSort = 'name';

    protected function model(): string
    {
        return ExportProfile::class;
    }

    /**
     * Gabarits proposés à la création d'un profil, un par logiciel cible.
     *
     * Ce sont des points de départ en lecture seule, tenus dans
     * config/payroll.php : un tenant en crée un profil qu'il ajuste ensuite.
     *
     * @return list<array<string, mixed>>
     */
    public function templates(): array
    {
        return config('payroll.export_templates', []);
    }

    protected function applyFilters(Builder $query, Criteria $criteria, Context $context): void
    {
        if ($format = $criteria->text('format')) {
            $query->where('format', $format);
        }
    }
}

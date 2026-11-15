<?php

namespace App\Services\Beneficiaries;

use App\Models\Beneficiary;
use App\Services\Support\ResourceService;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Database\Eloquent\Builder;

/**
 * Bénéficiaires suivis par un tenant.
 */
class BeneficiaryService extends ResourceService
{
    protected array $sortable = ['last_name', 'first_name', 'created_at'];

    protected string $defaultSort = 'last_name';

    protected function model(): string
    {
        return Beneficiary::class;
    }

    protected function applyFilters(Builder $query, Criteria $criteria, Context $context): void
    {
        if ($period = $criteria->text('status')) {
            $query->where('status', $period);
        }

        $this->applySearch($query, $criteria, ['last_name', 'first_name', 'address']);
    }

    /**
     * Signature de référence du bénéficiaire, que l'employé de terrain dépose
     * lors de sa visite.
     */
    public function storeSignature(Context $context, string $id, string $signature): Beneficiary
    {
        /** @var Beneficiary $beneficiary */
        $beneficiary = $this->find($context, $id);

        $beneficiary->update(['reference_signature' => $signature]);

        return $beneficiary->refresh();
    }
}

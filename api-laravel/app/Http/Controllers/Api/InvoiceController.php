<?php

namespace App\Http\Controllers\Api;

use App\Models\Invoice;
use App\Services\Billing\InvoiceService;
use App\Services\Support\ResourceService;
use App\Support\Context;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

/**
 * Factures émises aux tenants.
 */
class InvoiceController extends ResourceController
{
    public function __construct(private readonly InvoiceService $invoices) {}

    protected function service(): ResourceService
    {
        return $this->invoices;
    }

    /**
     * Règlement d'une facture.
     */
    public function pay(Request $request, string $id): JsonResponse
    {
        return $this->data($this->invoices->markPaid(Context::from($request), $id));
    }

    /**
     * Bascule en impayé : émet l'évènement que le SI du client attend pour
     * relancer.
     */
    public function markOverdue(Request $request, string $id): JsonResponse
    {
        return $this->data($this->invoices->markOverdue(Context::from($request), $id));
    }

    /**
     * @return array<string, mixed>
     */
    protected function rules(bool $creating, ?string $id = null): array
    {
        $required = $creating ? 'required' : 'sometimes';

        return [
            'number' => [$required, 'string', 'max:50', Rule::unique('invoices', 'number')->ignore($id)],
            'issued_on' => [$required, 'date'],
            'due_on' => [$required, 'date', 'after_or_equal:issued_on'],
            'amount_excl_tax' => [$required, 'numeric', 'min:0'],
            'amount_incl_tax' => [$required, 'numeric', 'min:0'],
            'status' => ['sometimes', Rule::in(Invoice::STATUSES)],
        ];
    }
}

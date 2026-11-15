<?php

namespace App\Services\Billing;

use App\Exceptions\Domain\NotFound;
use App\Models\Invoice;
use App\Models\InvoiceLine;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

/**
 * Lignes d'une facture.
 *
 * Le cloisonnement vient de la facture parente, résolue par InvoiceService.
 */
class InvoiceLineService
{
    public function __construct(private readonly InvoiceService $invoices) {}

    public function paginate(Context $context, string $invoiceId, Criteria $criteria): LengthAwarePaginator
    {
        return $this->invoice($context, $invoiceId)->lines()->getQuery()->paginate(perPage: $criteria->perPage);
    }

    public function find(Context $context, string $invoiceId, string $lineId): InvoiceLine
    {
        $line = $this->invoice($context, $invoiceId)->lines()->whereKey($lineId)->first();

        if ($line === null) {
            throw new NotFound('RESOURCE_NOT_FOUND', 'Cette ressource est introuvable.');
        }

        return $line;
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function create(Context $context, string $invoiceId, array $data): InvoiceLine
    {
        return $this->invoice($context, $invoiceId)->lines()->create($this->withTotal($data));
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function update(Context $context, string $invoiceId, string $lineId, array $data): InvoiceLine
    {
        $line = $this->find($context, $invoiceId, $lineId);

        $line->fill($data);
        $line->total = $line->quantity * (float) $line->unit_price;
        $line->save();

        return $line->refresh();
    }

    public function delete(Context $context, string $invoiceId, string $lineId): void
    {
        $this->find($context, $invoiceId, $lineId)->delete();
    }

    private function invoice(Context $context, string $invoiceId): Invoice
    {
        /** @var Invoice $invoice */
        $invoice = $this->invoices->find($context, $invoiceId);

        return $invoice;
    }

    /**
     * Le total est calculé par le serveur pour rester cohérent avec la ligne.
     *
     * @param  array<string, mixed>  $data
     * @return array<string, mixed>
     */
    private function withTotal(array $data): array
    {
        $data['total'] = ($data['quantity'] ?? 1) * (float) $data['unit_price'];

        return $data;
    }
}

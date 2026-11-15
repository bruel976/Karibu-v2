<?php

namespace App\Services\Billing;

use App\Exceptions\Domain\Conflict;
use App\Models\Invoice;
use App\Services\Support\ResourceService;
use App\Services\Webhooks\WebhookDispatcher;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Database\Eloquent\Builder;

/**
 * Factures émises aux tenants.
 */
class InvoiceService extends ResourceService
{
    protected array $sortable = ['number', 'issued_on', 'due_on', 'amount_incl_tax', 'status'];

    protected string $defaultSort = 'issued_on';

    protected array $detailRelations = ['lines'];

    protected string $duplicateMessage = 'Ce numéro de facture existe déjà.';

    public function __construct(private readonly WebhookDispatcher $webhooks) {}

    protected function model(): string
    {
        return Invoice::class;
    }

    protected function applyFilters(Builder $query, Criteria $criteria, Context $context): void
    {
        if ($period = $criteria->text('status')) {
            $query->where('status', $period);
        }

        if ($from = $criteria->text('du')) {
            $query->whereDate('issued_on', '>=', $from);
        }

        if ($to = $criteria->text('au')) {
            $query->whereDate('issued_on', '<=', $to);
        }
    }

    /**
     * Règlement d'une facture. L'opération n'est pas rejouable : une facture
     * déjà réglée ne doit pas pouvoir l'être deux fois.
     */
    public function markPaid(Context $context, string $id): Invoice
    {
        /** @var Invoice $invoice */
        $invoice = $this->resolve($context, $id);

        if ($invoice->status === 'paid') {
            throw new Conflict('INVOICE_ALREADY_PAID', 'Cette facture est déjà réglée.');
        }

        $invoice->update(['status' => 'paid']);
        $invoice->refresh();

        $this->webhooks->dispatch('invoice.paid', (string) $invoice->tenant_id, [
            'invoice_id' => $invoice->getKey(),
            'number' => $invoice->number,
            'amount' => $invoice->amount_incl_tax,
        ]);

        return $invoice;
    }

    /**
     * Bascule d'une facture en impayé. Le webhook part d'ici plutôt que d'un
     * simple PATCH de statut : c'est l'évènement que le SI du client attend
     * pour relancer, et il doit être émis quel que soit le chemin d'écriture.
     */
    public function markOverdue(Context $context, string $id): Invoice
    {
        /** @var Invoice $invoice */
        $invoice = $this->resolve($context, $id);

        if ($invoice->status === 'paid') {
            throw new Conflict('INVOICE_ALREADY_PAID', 'Cette facture est déjà réglée.');
        }

        if ($invoice->status === 'overdue') {
            throw new Conflict('INVOICE_ALREADY_OVERDUE', 'Cette facture est déjà marquée impayée.');
        }

        $invoice->update(['status' => 'overdue']);
        $invoice->refresh();

        $this->webhooks->dispatch('invoice.overdue', (string) $invoice->tenant_id, [
            'invoice_id' => $invoice->getKey(),
            'number' => $invoice->number,
            'amount' => $invoice->amount_incl_tax,
            'due_on' => $invoice->due_on?->toDateString(),
        ]);

        return $invoice;
    }
}

<?php

namespace App\Http\Controllers\Api;

use App\Services\Billing\InvoiceLineService;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Lignes d'une facture, imbriquées sous celle-ci.
 */
class InvoiceLineController extends ApiController
{
    public function __construct(private readonly InvoiceLineService $lines) {}

    public function index(Request $request, string $invoiceId): JsonResponse
    {
        return $this->paginated(
            $this->lines->paginate(Context::from($request), $invoiceId, Criteria::from($request)),
        );
    }

    public function show(Request $request, string $invoiceId, string $id): JsonResponse
    {
        return $this->data($this->lines->find(Context::from($request), $invoiceId, $id));
    }

    public function store(Request $request, string $invoiceId): JsonResponse
    {
        return $this->created(
            $this->lines->create(
                Context::from($request),
                $invoiceId,
                $request->validate($this->rules(creating: true)),
            ),
        );
    }

    public function update(Request $request, string $invoiceId, string $id): JsonResponse
    {
        return $this->data(
            $this->lines->update(
                Context::from($request),
                $invoiceId,
                $id,
                $request->validate($this->rules(creating: false)),
            ),
        );
    }

    public function destroy(Request $request, string $invoiceId, string $id): JsonResponse
    {
        $this->lines->delete(Context::from($request), $invoiceId, $id);

        return $this->noContent();
    }

    /**
     * @return array<string, mixed>
     */
    private function rules(bool $creating): array
    {
        $required = $creating ? 'required' : 'sometimes';

        return [
            'description' => [$required, 'string', 'max:255'],
            'quantity' => ['sometimes', 'integer', 'min:1'],
            'unit_price' => [$required, 'numeric', 'min:0'],
        ];
    }
}

<?php

namespace App\Http\Controllers\Api;

use App\Services\Beneficiaries\BeneficiaryService;
use App\Services\Support\ResourceService;
use App\Support\Context;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Bénéficiaires suivis par le tenant.
 */
class BeneficiaryController extends ResourceController
{
    public function __construct(private readonly BeneficiaryService $beneficiaries) {}

    protected function service(): ResourceService
    {
        return $this->beneficiaries;
    }

    /**
     * Signature de référence, que l'employé de terrain peut aussi déposer.
     */
    public function signature(Request $request, string $id): JsonResponse
    {
        $data = $request->validate([
            'reference_signature' => ['required', 'string', $this->maxSize('signature')],
        ]);

        return $this->data(
            $this->beneficiaries->storeSignature(
                Context::from($request),
                $id,
                $data['reference_signature'],
            ),
        );
    }

    /**
     * @return array<string, mixed>
     */
    protected function rules(bool $creating, ?string $id = null): array
    {
        $required = $creating ? 'required' : 'sometimes';

        return [
            'last_name' => [$required, 'string', 'max:120'],
            'first_name' => [$required, 'string', 'max:120'],
            'address' => ['nullable', 'string', 'max:255'],
            'phone' => ['nullable', 'string', 'max:30', 'regex:/^[0-9+ ]+$/'],
            'notes' => ['nullable', 'string'],
            'reference_signature' => ['nullable', 'string', $this->maxSize('signature')],
            'status' => ['sometimes', 'string', 'max:30'],
        ];
    }
}

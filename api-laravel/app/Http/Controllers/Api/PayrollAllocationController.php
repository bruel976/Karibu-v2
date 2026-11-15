<?php

namespace App\Http\Controllers\Api;

use App\Services\Payroll\AllocationService;
use App\Support\Context;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Ventilation des pointages en rubriques de paie : aperçu, puis génération.
 */
class PayrollAllocationController extends ApiController
{
    public function __construct(private readonly AllocationService $allocation) {}

    /**
     * Aperçu : ne écrit rien, sert à vérifier avant de figer.
     */
    public function preview(Request $request): JsonResponse
    {
        $data = $request->validate($this->rules());

        return $this->data(
            $this->allocation->preview(
                Context::from($request),
                $data['period'],
                $data['employee_id'] ?? null,
            ),
        );
    }

    /**
     * Génération : fige le résultat dans les lignes de paie. Rejouable.
     */
    public function generate(Request $request): JsonResponse
    {
        $data = $request->validate($this->rules());

        return $this->data(
            $this->allocation->generate(
                Context::from($request),
                $data['period'],
                $data['employee_id'] ?? null,
            ),
        );
    }

    /**
     * @return array<string, mixed>
     */
    private function rules(): array
    {
        return [
            'period' => ['required', 'string', 'date_format:Y-m'],
            'employee_id' => ['sometimes', 'uuid', 'exists:users,id'],
        ];
    }
}

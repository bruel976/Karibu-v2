<?php

namespace App\Http\Controllers\Api;

use App\Services\Pointages\PointageAnomalyService;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

/**
 * Anomalies d'un pointage, imbriquées sous celui-ci.
 */
class PointageAnomalyController extends ApiController
{
    public function __construct(private readonly PointageAnomalyService $anomalies) {}

    public function index(Request $request, string $pointageId): JsonResponse
    {
        return $this->paginated(
            $this->anomalies->paginate(Context::from($request), $pointageId, Criteria::from($request)),
        );
    }

    public function show(Request $request, string $pointageId, string $id): JsonResponse
    {
        return $this->data($this->anomalies->find(Context::from($request), $pointageId, $id));
    }

    public function store(Request $request, string $pointageId): JsonResponse
    {
        return $this->created(
            $this->anomalies->create(
                Context::from($request),
                $pointageId,
                $request->validate($this->rules(creating: true)),
            ),
        );
    }

    public function update(Request $request, string $pointageId, string $id): JsonResponse
    {
        return $this->data(
            $this->anomalies->update(
                Context::from($request),
                $pointageId,
                $id,
                $request->validate($this->rules(creating: false)),
            ),
        );
    }

    public function destroy(Request $request, string $pointageId, string $id): JsonResponse
    {
        $this->anomalies->delete(Context::from($request), $pointageId, $id);

        return $this->noContent();
    }

    /**
     * Résoudre (le fait est corrigé) ou justifier (elle ne vaut pas) une
     * anomalie. La note est exigée pour une justification : c'est la trace du
     * pourquoi, en cas de contrôle ou de litige.
     */
    public function resolve(Request $request, string $pointageId, string $id): JsonResponse
    {
        $data = $request->validate([
            'action' => ['required', Rule::in(['resolved', 'dismissed'])],
            'note' => ['nullable', 'string', 'max:2000', 'required_if:action,dismissed'],
        ]);

        return $this->data(
            $this->anomalies->resolve(
                Context::from($request),
                $pointageId,
                $id,
                $data['action'],
                $data['note'] ?? null,
            ),
        );
    }

    /**
     * @return array<string, mixed>
     */
    private function rules(bool $creating): array
    {
        $required = $creating ? 'required' : 'sometimes';

        return [
            'type' => [$required, 'string', 'max:50'],
            'message' => [$required, 'string'],
        ];
    }
}

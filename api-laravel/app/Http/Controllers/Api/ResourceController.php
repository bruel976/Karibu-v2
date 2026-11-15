<?php

namespace App\Http\Controllers\Api;

use App\Services\Support\ResourceService;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Socle des contrôleurs de ressource : les cinq actions REST, une seule fois.
 *
 * La couche présentation ne fait que trois choses : valider la forme des
 * entrées, décrire qui agit avec un Context, et envelopper ce que le service
 * renvoie. Elle ne construit aucune requête et ne connaît aucune règle métier.
 */
abstract class ResourceController extends ApiController
{
    abstract protected function service(): ResourceService;

    /**
     * Règles de validation de la ressource.
     *
     * @return array<string, mixed>
     */
    abstract protected function rules(bool $creating, ?string $id = null): array;

    public function index(Request $request): JsonResponse
    {
        return $this->paginated(
            $this->service()->paginate(Context::from($request), Criteria::from($request)),
        );
    }

    public function show(Request $request, string $id): JsonResponse
    {
        return $this->data($this->service()->find(Context::from($request), $id));
    }

    public function store(Request $request): JsonResponse
    {
        return $this->created(
            $this->service()->create(
                Context::from($request),
                $request->validate($this->rules(creating: true)),
            ),
        );
    }

    public function update(Request $request, string $id): JsonResponse
    {
        return $this->data(
            $this->service()->update(
                Context::from($request),
                $id,
                $request->validate($this->rules(creating: false, id: $id)),
            ),
        );
    }

    public function destroy(Request $request, string $id): JsonResponse
    {
        $this->service()->delete(Context::from($request), $id);

        return $this->noContent();
    }
}

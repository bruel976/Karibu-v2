<?php

namespace App\Http\Controllers\Api;

use App\Models\PointageSession;
use App\Services\Pointages\PointageService;
use App\Services\Support\ResourceService;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

/**
 * Pointages : le CRUD d'administration, et les deux gestes de terrain.
 */
class PointageSessionController extends ResourceController
{
    public function __construct(private readonly PointageService $pointages) {}

    protected function service(): ResourceService
    {
        return $this->pointages;
    }

    /**
     * Ses propres pointages, par défaut sur le mois courant.
     */
    public function mine(Request $request): JsonResponse
    {
        $request->validate(['mois' => ['sometimes', 'string', 'date_format:Y-m']]);

        return $this->paginated(
            $this->pointages->mine(
                Context::from($request),
                Criteria::from($request),
                $request->filled('mois') ? $request->string('mois')->toString() : null,
            ),
        );
    }

    /**
     * Pointer une arrivée.
     */
    public function arrival(Request $request): JsonResponse
    {
        return $this->created(
            $this->pointages->recordArrival(
                Context::from($request),
                $request->validate($this->arrivalRules()),
            ),
        );
    }

    /**
     * Pointer le départ d'une mission ouverte.
     */
    public function departure(Request $request, string $id): JsonResponse
    {
        return $this->data(
            $this->pointages->recordDeparture(
                Context::from($request),
                $id,
                $request->validate($this->departureRules()),
            ),
        );
    }

    /**
     * Pointer le départ sans identifiant : le serveur retrouve la mission
     * ouverte de l'employé. pointage_id reste accepté pour la lever d'ambiguïté.
     */
    public function departureForActor(Request $request): JsonResponse
    {
        $data = $request->validate(
            $this->departureRules() + ['pointage_id' => ['sometimes', 'uuid']],
        );

        $pointageId = $data['pointage_id'] ?? null;
        unset($data['pointage_id']);

        return $this->data(
            $this->pointages->recordDepartureForActor(Context::from($request), $pointageId, $data),
        );
    }

    /**
     * @return array<string, mixed>
     */
    private function arrivalRules(): array
    {
        return [
            'employee_id' => ['sometimes', 'uuid', 'exists:users,id'],
            'beneficiary_id' => ['nullable', 'uuid', 'exists:beneficiaries,id'],
            'location' => ['nullable', 'string', 'max:255'],
            'arrival_lat' => ['nullable', 'numeric', 'between:-90,90'],
            'arrival_lng' => ['nullable', 'numeric', 'between:-180,180'],
            'arrival_address' => ['nullable', 'string', 'max:255'],
            'arrival_gps_accuracy' => ['nullable', 'numeric', 'min:0'],
            'arrival_employee_signature' => ['nullable', 'string', $this->maxSize('signature')],
            'arrival_beneficiary_signature' => ['nullable', 'string', $this->maxSize('signature')],
            'arrival_beneficiary_name' => ['nullable', 'string', 'max:191'],
            'arrival_photo' => ['nullable', 'string', $this->maxSize('photo')],
            'arrival_device_id' => ['nullable', 'string', 'max:191'],
            'arrival_captured_time' => ['nullable', 'date_format:H:i,H:i:s'],
            'arrival_captured_date' => ['nullable', 'date', 'date_format:Y-m-d'],
        ];
    }

    /**
     * @return array<string, mixed>
     */
    private function departureRules(): array
    {
        return [
            'departure_lat' => ['nullable', 'numeric', 'between:-90,90'],
            'departure_lng' => ['nullable', 'numeric', 'between:-180,180'],
            'departure_address' => ['nullable', 'string', 'max:255'],
            'departure_gps_accuracy' => ['nullable', 'numeric', 'min:0'],
            'departure_employee_signature' => ['nullable', 'string', $this->maxSize('signature')],
            'departure_beneficiary_signature' => ['nullable', 'string', $this->maxSize('signature')],
            'departure_beneficiary_name' => ['nullable', 'string', 'max:191'],
            'departure_photo' => ['nullable', 'string', $this->maxSize('photo')],
            'departure_device_id' => ['nullable', 'string', 'max:191'],
        ];
    }

    /**
     * @return array<string, mixed>
     */
    protected function rules(bool $creating, ?string $id = null): array
    {
        // Les horaires d'un pointage existant ne se corrigent pas : ils sont
        // capturés au moment du geste (arrival/departure) et font foi. Seule
        // la création manuelle par l'administration les renseigne à la main.
        return [
            'employee_id' => ['sometimes', 'uuid', 'exists:users,id'],
            'beneficiary_id' => ['nullable', 'uuid', 'exists:beneficiaries,id'],
            'employee_name' => ['sometimes', 'string', 'max:191'],
            'date' => $creating ? ['required', 'date'] : ['prohibited'],
            'location' => ['nullable', 'string', 'max:255'],
            'arrival_time' => $creating ? ['required', 'date_format:H:i,H:i:s'] : ['prohibited'],
            'arrival_timestamp' => $creating ? ['required', 'date'] : ['prohibited'],
            'arrival_lat' => ['nullable', 'numeric', 'between:-90,90'],
            'arrival_lng' => ['nullable', 'numeric', 'between:-180,180'],
            'arrival_address' => ['nullable', 'string', 'max:255'],
            'arrival_gps_accuracy' => ['nullable', 'numeric', 'min:0'],
            'arrival_employee_signature' => ['nullable', 'string', $this->maxSize('signature')],
            'arrival_beneficiary_signature' => ['nullable', 'string', $this->maxSize('signature')],
            'arrival_beneficiary_name' => ['nullable', 'string', 'max:191'],
            'arrival_photo' => ['nullable', 'string', $this->maxSize('photo')],
            'arrival_device_id' => ['nullable', 'string', 'max:191'],
            'departure_time' => $creating ? ['nullable', 'date_format:H:i,H:i:s'] : ['prohibited'],
            'departure_timestamp' => $creating
                ? ['nullable', 'date', 'after_or_equal:arrival_timestamp']
                : ['prohibited'],
            'departure_lat' => ['nullable', 'numeric', 'between:-90,90'],
            'departure_lng' => ['nullable', 'numeric', 'between:-180,180'],
            'departure_address' => ['nullable', 'string', 'max:255'],
            'departure_gps_accuracy' => ['nullable', 'numeric', 'min:0'],
            'departure_employee_signature' => ['nullable', 'string', $this->maxSize('signature')],
            'departure_beneficiary_signature' => ['nullable', 'string', $this->maxSize('signature')],
            'departure_beneficiary_name' => ['nullable', 'string', 'max:191'],
            'departure_photo' => ['nullable', 'string', $this->maxSize('photo')],
            'departure_device_id' => ['nullable', 'string', 'max:191'],
            'status' => ['sometimes', Rule::in(PointageSession::STATUSES)],
        ];
    }
}

<?php

namespace App\Http\Controllers\Api;

use App\Models\GdprRequest;
use App\Services\Platform\GdprExecutor;
use App\Services\Platform\GdprRequestService;
use App\Services\Support\ResourceService;
use App\Support\Context;
use Illuminate\Http\Request;
use Illuminate\Http\Response;
use Illuminate\Validation\Rule;
use Symfony\Component\HttpFoundation\Response as Status;

/**
 * Demandes RGPD : export ou suppression des données d'un utilisateur.
 */
class GdprRequestController extends ResourceController
{
    public function __construct(
        private readonly GdprRequestService $requests,
        private readonly GdprExecutor $executor,
    ) {}

    protected function service(): ResourceService
    {
        return $this->requests;
    }

    /**
     * Fichier d'un export traité.
     *
     * Rendu tel quel plutôt qu'enveloppé : c'est le dossier que la personne
     * doit pouvoir enregistrer et relire, pas une donnée d'API.
     */
    public function download(Request $request, string $id): Response
    {
        /** @var GdprRequest $demande */
        $demande = $this->requests->find(Context::from($request), $id);

        $file = $this->executor->file($demande);

        return response($file['bytes'], Status::HTTP_OK, [
            'Content-Type' => $file['mime_type'],
            'Content-Disposition' => 'attachment; filename="'.$file['filename'].'"',
            'Content-Length' => (string) strlen($file['bytes']),
        ]);
    }

    /**
     * @return array<string, mixed>
     */
    protected function rules(bool $creating, ?string $id = null): array
    {
        if (! $creating) {
            return [
                'status' => ['sometimes', Rule::in(GdprRequest::STATUSES)],
                'result_url' => ['nullable', 'string', 'max:500'],
            ];
        }

        return [
            'user_id' => ['required', 'uuid', 'exists:users,id'],
            'type' => ['required', Rule::in(GdprRequest::TYPES)],
            'status' => ['sometimes', Rule::in(GdprRequest::STATUSES)],
        ];
    }
}

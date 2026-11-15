<?php

namespace App\Http\Controllers\Api;

use App\Models\ReportJob;
use App\Services\Reports\ReportJobService;
use App\Support\Context;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Response;
use Symfony\Component\HttpFoundation\Response as Status;

/**
 * Rapports de pointages.
 *
 * Deux réponses de nature différente cohabitent ici. Les demandes et leur suivi
 * prennent l'enveloppe JSON du projet ; le téléchargement rend le fichier
 * lui-même, avec son type et son nom. Un document n'est pas une donnée à
 * envelopper : le mettre en base64 dans du JSON obligerait le client à le
 * reconstituer pour l'ouvrir, et gonflerait la réponse d'un tiers.
 */
class ReportController extends ApiController
{
    public function __construct(private readonly ReportJobService $reports) {}

    /**
     * Rapport mensuel, rendu sur-le-champ.
     */
    public function monthly(Request $request): Response
    {
        $data = $request->validate([
            'month' => ['required', 'string', 'date_format:Y-m'],
            // « all » vaut « tous les employés », comme dans le client actuel.
            'employee_id' => ['sometimes', 'nullable', 'string'],
        ]);

        return $this->file($this->reports->monthly(
            Context::from($request),
            $data['month'],
            $data['employee_id'] ?? null,
        ));
    }

    /**
     * Demande de rapport sur plage libre, traitée par la file.
     */
    public function store(Request $request): JsonResponse
    {
        $data = $request->validate([
            'type' => ['sometimes', 'string', 'in:'.implode(',', ReportJob::TYPES)],
            'start_date' => ['required', 'date_format:Y-m-d'],
            'end_date' => ['required', 'date_format:Y-m-d'],
            'employee_ids' => ['sometimes', 'array'],
            'employee_ids.*' => ['uuid'],
            'format' => ['sometimes', 'string', 'in:'.implode(',', ReportJob::FORMATS)],
            'options' => ['sometimes', 'array'],
            'options.include_signatures' => ['sometimes', 'boolean'],
            'options.include_statistics' => ['sometimes', 'boolean'],
        ]);

        return $this->data(
            $this->reports->enqueue(Context::from($request), $data),
            Status::HTTP_ACCEPTED,
        );
    }

    public function status(Request $request, string $job): JsonResponse
    {
        return $this->data($this->reports->status(Context::from($request), $job));
    }

    public function download(Request $request, string $job): Response
    {
        return $this->file($this->reports->download(Context::from($request), $job));
    }

    /**
     * @param  array{filename: string, mime_type: string, bytes: string}  $file
     */
    private function file(array $file): Response
    {
        return response($file['bytes'], Status::HTTP_OK, [
            'Content-Type' => $file['mime_type'],
            'Content-Disposition' => 'attachment; filename="'.$file['filename'].'"',
            'Content-Length' => (string) strlen($file['bytes']),
        ]);
    }
}

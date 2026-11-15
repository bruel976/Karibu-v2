<?php

namespace App\Http\Controllers\Api;

use App\Services\Payroll\ExportService;
use App\Support\Context;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Export des lignes de paie vers le fichier du logiciel cible.
 *
 * Le fichier est rendu en base64 dans l'enveloppe du projet plutôt qu'en
 * téléchargement direct : le backoffice l'affiche, le vérifie, puis le remet à
 * l'utilisateur — et les avertissements accompagnent le contenu.
 */
class PayrollExportController extends ApiController
{
    public function __construct(private readonly ExportService $exports) {}

    public function store(Request $request): JsonResponse
    {
        $data = $request->validate([
            'period' => ['required', 'string', 'date_format:Y-m'],
            'profile_id' => ['sometimes', 'uuid'],
        ]);

        return $this->created(
            $this->exports->generate(
                Context::from($request),
                $data['period'],
                $data['profile_id'] ?? null,
            ),
        );
    }
}

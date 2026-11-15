<?php

namespace App\Http\Controllers\Api;

use App\Models\ExportProfile;
use App\Services\Payroll\ExportProfileService;
use App\Services\Support\ResourceService;
use Illuminate\Http\JsonResponse;
use Illuminate\Validation\Rule;

/**
 * Profils d'export de paie.
 */
class ExportProfileController extends ResourceController
{
    public function __construct(private readonly ExportProfileService $profiles) {}

    protected function service(): ResourceService
    {
        return $this->profiles;
    }

    /**
     * Modèles proposés à la création d'un profil.
     */
    public function templates(): JsonResponse
    {
        return $this->data($this->profiles->templates());
    }

    /**
     * @return array<string, mixed>
     */
    protected function rules(bool $creating, ?string $id = null): array
    {
        $required = $creating ? 'required' : 'sometimes';

        return [
            'name' => [$required, 'string', 'max:191'],
            'format' => [$required, Rule::in(ExportProfile::FORMATS)],
            'encoding' => ['nullable', 'string', 'max:30'],
            'separator' => ['nullable', 'string', 'max:5'],
            'decimal_separator' => ['nullable', 'string', 'max:5'],
            'decimal_places' => ['nullable', 'integer', 'min:0', 'max:6'],
            'include_header' => ['sometimes', 'boolean'],
            'column_mapping' => ['nullable', 'array'],
        ];
    }
}

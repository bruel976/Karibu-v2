<?php

namespace App\Http\Controllers\Api;

use App\Services\Platform\PlatformOptionService;
use App\Services\Support\ResourceService;
use Illuminate\Validation\Rule;

/**
 * Options activables de la plateforme.
 */
class PlatformOptionController extends ResourceController
{
    public function __construct(private readonly PlatformOptionService $options) {}

    protected function service(): ResourceService
    {
        return $this->options;
    }

    /**
     * @return array<string, mixed>
     */
    protected function rules(bool $creating, ?string $id = null): array
    {
        $required = $creating ? 'required' : 'sometimes';

        return [
            'slug' => [
                $required, 'string', 'max:60', 'regex:/^[a-z0-9_-]+$/',
                Rule::unique('platform_options', 'slug')->ignore($id),
            ],
            'name' => [$required, 'string', 'max:120'],
            'description' => ['nullable', 'string'],
            'is_active' => ['sometimes', 'boolean'],
        ];
    }
}

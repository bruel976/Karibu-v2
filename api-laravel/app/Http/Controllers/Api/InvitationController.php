<?php

namespace App\Http\Controllers\Api;

use App\Services\Identity\InvitationService;
use App\Services\Support\ResourceService;
use App\Support\Context;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Codes d'invitation permettant à un compte de finaliser son onboarding.
 */
class InvitationController extends ResourceController
{
    public function __construct(private readonly InvitationService $invitations) {}

    protected function service(): ResourceService
    {
        return $this->invitations;
    }

    /**
     * L'émission renvoie le code en clair : c'est la seule fois où il est visible.
     */
    public function store(Request $request): JsonResponse
    {
        $data = $request->validate($this->rules(creating: true));

        return $this->created(
            $this->invitations->issue(
                Context::from($request),
                $data['user_id'],
                $data['validite_jours'] ?? null,
            ),
        );
    }

    /**
     * @return array<string, mixed>
     */
    protected function rules(bool $creating, ?string $id = null): array
    {
        return [
            'user_id' => ['required', 'uuid', 'exists:users,id'],
            'validite_jours' => ['sometimes', 'integer', 'min:1', 'max:90'],
        ];
    }
}

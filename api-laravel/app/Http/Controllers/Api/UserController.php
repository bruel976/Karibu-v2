<?php

namespace App\Http\Controllers\Api;

use App\Models\User;
use App\Rules\PasswordPolicy;
use App\Services\Identity\UserService;
use App\Services\Support\ResourceService;
use App\Support\Context;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

/**
 * Comptes d'un tenant : équipe et employés de terrain.
 */
class UserController extends ResourceController
{
    public function __construct(private readonly UserService $users) {}

    protected function service(): ResourceService
    {
        return $this->users;
    }

    /**
     * Retirer un compte le désactive : ses pointages doivent rester lisibles, et
     * la clé étrangère RESTRICT s'oppose de toute façon à sa disparition.
     */
    public function destroy(Request $request, string $id): JsonResponse
    {
        return $this->data($this->users->deactivate(Context::from($request), $id));
    }

    /**
     * Suppression définitive, pour un compte créé par erreur et sans historique.
     * Un compte qui a des pointages ou des lignes de paie sera refusé en 409.
     */
    public function hardDestroy(Request $request, string $id): JsonResponse
    {
        $this->users->delete(Context::from($request), $id);

        return $this->noContent();
    }

    /**
     * @return array<string, mixed>
     */
    protected function rules(bool $creating, ?string $id = null): array
    {
        $required = $creating ? 'required' : 'sometimes';

        return [
            'phone' => [$required, 'string', 'max:30', 'regex:/^[0-9+ ]+$/', Rule::unique('users', 'phone')->ignore($id)],
            'role' => [$required, 'string', Rule::in(User::ROLES)],
            'tenant_id' => ['nullable', 'uuid', 'exists:tenants,id'],
            'status' => ['sometimes', Rule::in(User::STATUSES)],
            'last_name' => [$required, 'string', 'max:120'],
            'first_name' => [$required, 'string', 'max:120'],
            // Canal principal des codes à usage unique : obligatoire et unique.
            'email' => [$required, 'email', 'max:191', Rule::unique('users', 'email')->ignore($id)],
            'digitised_signature' => ['nullable', 'string', $this->maxSize('signature')],
            'payroll_number' => ['nullable', 'string', 'max:50'],
            'payroll_contract_type' => ['nullable', 'string', 'max:50'],
            'payroll_quota_minutes' => ['nullable', 'integer', 'min:0'],
            'payroll_quota_period' => ['nullable', 'string', 'max:30'],
            'payroll_establishment' => ['nullable', 'string', 'max:120'],
            'standard_start_time' => ['nullable', 'date_format:H:i,H:i:s'],
            'password' => PasswordPolicy::rules($this->roleVise($id), required: false),
            'password_reset_required' => ['sometimes', 'boolean'],
            'fcm_token' => ['nullable', 'string', 'max:255'],
        ];
    }

    /**
     * Rôle qui déterminera la politique de mot de passe.
     *
     * Le seuil suit le rôle visé : promouvoir un employé impose de poser en même
     * temps un mot de passe au niveau de son nouveau rôle. À défaut de rôle dans
     * la requête, c'est celui du compte, que seule la couche métier peut lire.
     */
    private function roleVise(?string $id): ?string
    {
        $requested = request()->string('role')->toString();

        if ($requested !== '') {
            return $requested;
        }

        if ($id === null) {
            return null;
        }

        return $this->users->currentRole(Context::from(request()), $id);
    }
}

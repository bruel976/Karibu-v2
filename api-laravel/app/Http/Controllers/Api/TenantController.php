<?php

namespace App\Http\Controllers\Api;

use App\Models\Tenant;
use App\Services\Support\ResourceService;
use App\Services\Tenants\TenantService;
use App\Support\Context;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

/**
 * Clients SaaS, et paramètres que chaque tenant gère lui-même.
 */
class TenantController extends ResourceController
{
    public function __construct(private readonly TenantService $tenants) {}

    protected function service(): ResourceService
    {
        return $this->tenants;
    }

    /**
     * Paramètres de son propre tenant.
     */
    public function settings(Request $request): JsonResponse
    {
        return $this->data($this->tenants->settings(Context::from($request)));
    }

    /**
     * Modification de ses propres paramètres : les champs plateforme — forfait,
     * statut, date d'expiration, MRR — n'y figurent pas.
     */
    public function updateSettings(Request $request): JsonResponse
    {
        return $this->data(
            $this->tenants->updateSettings(
                Context::from($request),
                $request->validate($this->settingsRules()),
            ),
        );
    }

    /**
     * Jeton d'usurpation : bref, non renouvelable, et tracé.
     */
    public function impersonate(Request $request, string $id): JsonResponse
    {
        return $this->created($this->tenants->impersonate(Context::from($request), $id));
    }

    /**
     * Rétablissement d'un client supprimé (soft-delete annulé).
     */
    public function restore(Request $request, string $id): JsonResponse
    {
        return $this->data($this->tenants->restore(Context::from($request), $id));
    }

    /**
     * Purge RGPD : anonymisation des données personnelles du client, les
     * pièces comptables (factures, pointages, paie) étant conservées.
     */
    public function anonymize(Request $request, string $id): JsonResponse
    {
        return $this->data($this->tenants->anonymize(Context::from($request), $id));
    }

    /**
     * Tableau de bord du tenant.
     */
    public function dashboard(Request $request): JsonResponse
    {
        return $this->data($this->tenants->dashboard(Context::from($request)));
    }

    /**
     * Logo du tenant.
     */
    public function logo(Request $request): JsonResponse
    {
        return $this->data(['logo' => $this->tenants->logo(Context::from($request))]);
    }

    public function updateLogo(Request $request): JsonResponse
    {
        $data = $request->validate([
            'logo' => ['required', 'string', $this->maxSize('logo')],
        ]);

        return $this->data($this->tenants->updateLogo(Context::from($request), $data['logo']));
    }

    public function deleteLogo(Request $request): JsonResponse
    {
        $this->tenants->removeLogo(Context::from($request));

        return $this->noContent();
    }

    /**
     * État de la clé d'API : jamais sa valeur, seul son hash est conservé.
     */
    public function apiKey(Request $request): JsonResponse
    {
        return $this->data($this->tenants->apiKeyStatus(Context::from($request)));
    }

    /**
     * Génère une clé d'API et la renvoie en clair, la seule fois où elle est
     * visible. La précédente cesse aussitôt d'être valable.
     */
    public function generateApiKey(Request $request): JsonResponse
    {
        return $this->created($this->tenants->generateApiKey(Context::from($request)));
    }

    public function revokeApiKey(Request $request): JsonResponse
    {
        $this->tenants->revokeApiKey(Context::from($request));

        return $this->noContent();
    }

    /**
     * @return array<string, mixed>
     */
    private function settingsRules(): array
    {
        return [
            'name' => ['sometimes', 'string', 'max:191'],
            'siret' => ['nullable', 'string', 'max:20'],
            'address' => ['sometimes', 'string', 'max:255'],
            'contact_user_id' => ['nullable', 'uuid', 'exists:users,id'],
            'signature_required' => ['sometimes', 'boolean'],
            'geolocation_required' => ['sometimes', 'boolean'],
            'sms_notifications' => ['sometimes', 'boolean'],
            'standard_start_time' => ['sometimes', 'date_format:H:i,H:i:s'],
            'late_threshold_minutes' => ['sometimes', 'integer', 'min:0', 'max:1440'],
            'min_duration_minutes' => ['sometimes', 'integer', 'min:0', 'max:720'],
            'payroll_target_software' => ['sometimes', 'string', 'max:50'],
            'payroll_management_mode' => ['nullable', 'string', 'max:50'],
            'payroll_night_start' => ['sometimes', 'date_format:H:i,H:i:s'],
            'payroll_night_end' => ['sometimes', 'date_format:H:i,H:i:s'],
            'payroll_export_profile_id' => ['nullable', 'uuid', 'exists:export_profiles,id'],
            'logo' => ['nullable', 'string', $this->maxSize('logo')],
        ];
    }

    /**
     * @return array<string, mixed>
     */
    protected function rules(bool $creating, ?string $id = null): array
    {
        $required = $creating ? 'required' : 'sometimes';
        // En modification, l'unicité email/téléphone s'apprécie par rapport au
        // contact actuel du tenant, pas à sa propre fiche.
        $contactUserId = $creating || $id === null
            ? null
            : Tenant::query()->whereKey($id)->value('contact_user_id');

        return [
            'code' => [$required, 'string', 'max:50', Rule::unique('tenants', 'code')->ignore($id)],
            'name' => [$required, 'string', 'max:191'],
            'siret' => ['nullable', 'string', 'max:20'],
            'address' => [$required, 'string', 'max:255'],
            'contact_user_id' => ['nullable', 'uuid', 'exists:users,id'],
            // Référent du client : si l'un des quatre champs est renseigné, les
            // quatre le sont. En création, le bloc provoque la création
            // automatique du compte tenant_admin (sans mot de passe, première
            // connexion OTP) ; en modification, il met à jour ce compte.
            ...($creating ? [
                'referent_first_name' => ['required_with:referent_last_name,referent_email,referent_phone', 'string', 'max:120'],
                'referent_last_name' => ['required_with:referent_first_name,referent_email,referent_phone', 'string', 'max:120'],
                'referent_email' => [
                    'required_with:referent_first_name,referent_last_name,referent_phone',
                    'email', 'max:191', Rule::unique('users', 'email'),
                ],
                'referent_phone' => [
                    'required_with:referent_first_name,referent_last_name,referent_email',
                    'string', 'max:30', 'regex:/^[0-9+ ]+$/', Rule::unique('users', 'phone'),
                ],
            ] : [
                'referent_first_name' => ['required_with:referent_last_name,referent_email,referent_phone', 'string', 'max:120'],
                'referent_last_name' => ['required_with:referent_first_name,referent_email,referent_phone', 'string', 'max:120'],
                'referent_email' => [
                    'required_with:referent_first_name,referent_last_name,referent_phone',
                    'email', 'max:191', Rule::unique('users', 'email')->ignore($contactUserId),
                ],
                'referent_phone' => [
                    'required_with:referent_first_name,referent_last_name,referent_email',
                    'string', 'max:30', 'regex:/^[0-9+ ]+$/', Rule::unique('users', 'phone')->ignore($contactUserId),
                ],
            ]),
            'plan_id' => [$required, 'string', 'exists:plans,id'],
            'status' => ['sometimes', Rule::in(Tenant::STATUSES)],
            'expires_on' => [$required, 'date'],
            'signature_required' => ['sometimes', 'boolean'],
            'geolocation_required' => ['sometimes', 'boolean'],
            'sms_notifications' => ['sometimes', 'boolean'],
            'standard_start_time' => ['sometimes', 'date_format:H:i,H:i:s'],
            'late_threshold_minutes' => ['sometimes', 'integer', 'min:0', 'max:1440'],
            'min_duration_minutes' => ['sometimes', 'integer', 'min:0', 'max:720'],
            'payroll_target_software' => ['sometimes', 'string', 'max:50'],
            'payroll_management_mode' => ['nullable', 'string', 'max:50'],
            'payroll_night_start' => ['sometimes', 'date_format:H:i,H:i:s'],
            'payroll_night_end' => ['sometimes', 'date_format:H:i,H:i:s'],
            'payroll_export_profile_id' => ['nullable', 'uuid', 'exists:export_profiles,id'],
            'logo' => ['nullable', 'string', $this->maxSize('logo')],
            'mrr' => ['sometimes', 'numeric', 'min:0'],
        ];
    }
}

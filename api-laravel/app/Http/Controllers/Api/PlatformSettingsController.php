<?php

namespace App\Http\Controllers\Api;

use App\Models\PlatformSetting;
use App\Services\Platform\PlatformSettingsService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Réglages de la plateforme.
 *
 * Trois surfaces : la vue complète du super_admin, secrets masqués ; le
 * sous-ensemble public dont l'écran de connexion et la page d'accueil ont
 * besoin ; et le test du compte d'envoi.
 */
class PlatformSettingsController extends ApiController
{
    public function __construct(private readonly PlatformSettingsService $settings) {}

    public function show(): JsonResponse
    {
        return $this->data($this->settings->masked());
    }

    public function update(Request $request): JsonResponse
    {
        return $this->data(
            $this->settings->update(
                $request->validate($this->rules()),
                $this->currentUser($request),
                $request->ip(),
            ),
        );
    }

    /**
     * Lecture sans authentification. Le service décide de ce qui sort.
     */
    public function publicSettings(): JsonResponse
    {
        return $this->data($this->settings->publicSubset());
    }

    public function testEmail(Request $request): JsonResponse
    {
        $data = $request->validate([
            'to' => ['required', 'string', 'email', 'max:255'],
        ]);

        return $this->data(
            $this->settings->sendTestEmail(
                mb_strtolower(trim($data['to'])),
                $this->currentUser($request),
                $request->ip(),
            ),
        );
    }

    /**
     * Chaque champ est optionnel : l'écriture est un patch.
     *
     * Les chaînes sont nullable parce que le middleware du framework convertit
     * la chaîne vide en null avant la validation, et qu'un champ vidé est une
     * intention légitime : « non renseigné ». Le mode OTP fait exception, il
     * n'a pas de valeur vide.
     *
     * @return array<string, array<int, string>>
     */
    private function rules(): array
    {
        return [
            'otp_mode' => ['sometimes', 'string', 'in:'.implode(',', PlatformSetting::OTP_MODES)],

            'smtp' => ['sometimes', 'array'],
            'smtp.host' => ['sometimes', 'nullable', 'string', 'max:255'],
            'smtp.port' => ['sometimes', 'integer', 'min:1', 'max:65535'],
            'smtp.secure' => ['sometimes', 'boolean'],
            'smtp.user' => ['sometimes', 'nullable', 'string', 'max:255'],
            'smtp.password' => ['sometimes', 'nullable', 'string', 'max:255'],
            'smtp.from' => ['sometimes', 'nullable', 'string', 'max:255'],

            'twilio' => ['sometimes', 'array'],
            'twilio.sid' => ['sometimes', 'nullable', 'string', 'max:255'],
            'twilio.auth_token' => ['sometimes', 'nullable', 'string', 'max:255'],
            'twilio.from' => ['sometimes', 'nullable', 'string', 'max:30'],

            'contact' => ['sometimes', 'array'],
            // Adresse et numéro d'affichage, pas d'envoi : le numéro accepte
            // une mise en forme lisible, contrairement aux téléphones du
            // domaine qui sont des chaînes de chiffres.
            'contact.email' => ['sometimes', 'nullable', 'string', 'email', 'max:255'],
            'contact.phone' => ['sometimes', 'nullable', 'string', 'max:30', 'regex:/^[0-9+\s().-]*$/'],
            'contact.location' => ['sometimes', 'nullable', 'string', 'max:120'],
        ];
    }
}

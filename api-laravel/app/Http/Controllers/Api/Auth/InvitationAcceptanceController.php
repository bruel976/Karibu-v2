<?php

namespace App\Http\Controllers\Api\Auth;

use App\Http\Controllers\Api\ApiController;
use App\Rules\PasswordPolicy;
use App\Services\Auth\AccountService;
use App\Services\Auth\AuditLogger;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * Finalisation de l'onboarding avec un code d'invitation.
 *
 * L'utilisateur a été créé par son tenant avec le statut invitation et sans mot
 * de passe ; il pose ici son mot de passe et devient actif.
 */
class InvitationAcceptanceController extends ApiController
{
    public function __construct(
        private readonly AuditLogger $audit,
        private readonly AuthController $auth,
        private readonly AccountService $accounts,
    ) {}

    public function accept(Request $request): JsonResponse
    {
        $data = $request->validate([
            'phone' => ['required', 'string', 'max:30'],
            'invitation_code' => ['required', 'string', 'max:64'],
            'mot_de_passe' => ['required', 'string'],
            'device_id' => ['nullable', 'string', 'max:191'],
        ]);

        $user = $this->accounts->byPhone($data['phone']);

        if ($user === null) {
            return $this->invalidInvitation();
        }

        $invitation = $this->accounts->validInvitation($user, $data['invitation_code']);

        if ($invitation === null) {
            return $this->invalidInvitation();
        }

        // Contrôle placé après la vérification du code : avant, il révélerait
        // l'existence du compte à qui n'a pas l'invitation. Sans lui, une
        // invitation restée valide rouvrirait un compte volontairement fermé.
        if ($user->status === 'inactive') {
            return $this->error(
                'ACCOUNT_DISABLED',
                'Ce compte est désactivé.',
                Response::HTTP_FORBIDDEN,
            );
        }

        // La politique dépend du rôle du compte, que seule la vérification de
        // l'invitation permet de connaître : elle est donc appliquée ici. Cet
        // ordre ne révèle rien, il faut déjà détenir un code valide pour y
        // parvenir.
        $request->validate([
            'mot_de_passe' => PasswordPolicy::rules((string) $user->role),
        ]);

        $user = $this->accounts->completeInvitation($user, $data['mot_de_passe']);

        $this->audit->record('auth.invitation_accepted', $user, $request->ip());

        return $this->auth->completeLogin($request, $user, 'auth.login_invitation');
    }

    /**
     * Réponse volontairement indifférenciée : ni l'existence du compte ni celle
     * de l'invitation ne doivent être déductibles.
     */
    private function invalidInvitation(): JsonResponse
    {
        return $this->error(
            'INVALID_INVITATION',
            "Ce code d'invitation est invalide ou expiré.",
            Response::HTTP_UNAUTHORIZED,
        );
    }
}

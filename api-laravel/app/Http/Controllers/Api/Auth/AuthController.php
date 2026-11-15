<?php

namespace App\Http\Controllers\Api\Auth;

use App\Http\Controllers\Api\ApiController;
use App\Models\User;
use App\Rules\PasswordPolicy;
use App\Services\Auth\AccountService;
use App\Services\Auth\AuditLogger;
use App\Services\Auth\TokenService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * Connexion par mot de passe, renouvellement de jeton, déconnexion et
 * self-service du compte.
 *
 * Les deux parcours de connexion, mot de passe et OTP, émettent le même jeton.
 */
class AuthController extends ApiController
{
    public function __construct(
        private readonly TokenService $tokens,
        private readonly AuditLogger $audit,
        private readonly AccountService $accounts,
    ) {}

    /**
     * Connexion par adresse e-mail et mot de passe.
     */
    public function login(Request $request): JsonResponse
    {
        $data = $request->validate([
            'email' => ['required', 'string', 'email', 'max:191'],
            'password' => ['required', 'string', 'max:100'],
            'device_id' => ['nullable', 'string', 'max:191'],
        ]);

        $user = $this->accounts->byEmail($data['email']);

        if ($user === null) {
            // Consomme un temps comparable à une vérification réelle pour ne pas
            // révéler l'existence du compte par la durée de la réponse.
            $this->accounts->consumeVerificationTime($data['password']);

            return $this->invalidCredentials($request, null);
        }

        if (! $this->accounts->passwordMatches($user, $data['password'])) {
            return $this->invalidCredentials($request, $user);
        }

        if ($refusal = $this->rejectUnavailableAccount($user)) {
            return $refusal;
        }

        return $this->completeLogin($request, $user, 'auth.login');
    }

    /**
     * Échange un jeton de rafraîchissement contre un nouveau couple.
     */
    public function refresh(Request $request): JsonResponse
    {
        $data = $request->validate([
            'refresh_token' => ['required', 'string'],
            'device_id' => ['nullable', 'string', 'max:191'],
        ]);

        $tokens = $this->tokens->refresh(
            $data['refresh_token'],
            $data['device_id'] ?? null,
            $request->userAgent(),
        );

        if ($tokens === null) {
            return $this->error(
                'INVALID_REFRESH_TOKEN',
                'Ce jeton de rafraîchissement est invalide ou expiré.',
                Response::HTTP_UNAUTHORIZED,
            );
        }

        return $this->data(['tokens' => $tokens]);
    }

    /**
     * Déconnexion : révoque le jeton de rafraîchissement fourni, ou toutes les
     * sessions avec tout=true.
     */
    public function logout(Request $request): JsonResponse
    {
        $data = $request->validate([
            'refresh_token' => ['nullable', 'string'],
            'tout' => ['sometimes', 'boolean'],
        ]);

        $user = $this->currentUser($request);

        if ($request->boolean('tout')) {
            $revoked = $this->tokens->revokeAll($user);
        } else {
            $revoked = isset($data['refresh_token']) && $this->tokens->revoke($data['refresh_token']) ? 1 : 0;
        }

        $this->audit->record('auth.logout', $user, $request->ip());

        return $this->data(['revoked_sessions' => $revoked]);
    }

    /**
     * Compte de l'utilisateur courant, avec son rôle et ses autorisations.
     */
    public function me(Request $request): JsonResponse
    {
        $user = $this->currentUser($request);

        return $this->data([
            'user' => $user,
            'role' => $user->role,
            'tenant' => $this->accounts->tenantOf($user),
            'permissions' => $user->permissions(),
            'password_reset_required' => (bool) $user->password_reset_required,
            'pending_email' => $user->emailChangeRequest()->valid()->value('email'),
        ]);
    }

    /**
     * Changement de mot de passe. Toutes les sessions sont révoquées et un
     * nouveau couple de jetons est renvoyé.
     */
    public function changePassword(Request $request): JsonResponse
    {
        $user = $this->currentUser($request);

        $data = $request->validate([
            'mot_de_passe_actuel' => ['nullable', 'string', 'max:100'],
            'nouveau_mot_de_passe' => PasswordPolicy::rules((string) $user->role),
        ]);

        // Un compte issu d'une invitation n'a pas encore de mot de passe.
        if ($user->password_hash !== null) {
            $current = $data['mot_de_passe_actuel'] ?? '';

            if ($current === '' || ! $this->accounts->passwordMatches($user, $current)) {
                return $this->error(
                    'INVALID_CREDENTIALS',
                    'Le mot de passe actuel est incorrect.',
                    Response::HTTP_UNPROCESSABLE_ENTITY,
                );
            }
        }

        $this->accounts->changePassword($user, $data['nouveau_mot_de_passe']);

        $this->tokens->revokeAll($user);

        $this->audit->record('auth.password_changed', $user, $request->ip());

        return $this->data([
            'tokens' => $this->tokens->issue($user, $request->string('device_id')->toString() ?: null, $request->userAgent()),
        ]);
    }

    /**
     * Mise à jour par l'utilisateur de ses propres informations.
     */
    public function profile(Request $request): JsonResponse
    {
        $user = $this->currentUser($request);

        $data = $request->validate([
            'last_name' => ['sometimes', 'string', 'max:120'],
            'first_name' => ['sometimes', 'string', 'max:120'],
            // L'adresse ne se change plus ici : elle porte les codes de
            // connexion, et l'écrire sans preuve d'accès laisserait une faute de
            // frappe couper le compte de son canal. Refus explicite plutôt que
            // champ ignoré en silence, pour qu'un client resté sur l'ancien
            // contrat s'en aperçoive.
            'email' => ['prohibited'],
            'digitised_signature' => ['nullable', 'string', $this->maxSize('signature')],
            'fcm_token' => ['nullable', 'string', 'max:255'],
        ], [
            'email.prohibited' => "L'adresse e-mail se change par POST /auth/email, avec confirmation par code.",
        ]);

        return $this->data($this->accounts->updateProfile($user, $data));
    }

    /**
     * Réponse commune aux deux parcours de connexion.
     */
    public function completeLogin(Request $request, User $user, string $action): JsonResponse
    {
        $this->accounts->recordLogin($user);

        $this->audit->record($action, $user, $request->ip());

        return $this->data([
            'user' => $user,
            'role' => $user->role,
            'permissions' => $user->permissions(),
            'password_reset_required' => (bool) $user->password_reset_required,
            'tokens' => $this->tokens->issue(
                $user,
                $request->string('device_id')->toString() ?: null,
                $request->userAgent(),
            ),
        ]);
    }

    /**
     * Un compte inactif ou en attente d'invitation ne peut pas se connecter.
     */
    public function rejectUnavailableAccount(User $user): ?JsonResponse
    {
        if ($user->status === 'invited') {
            return $this->error(
                'INVITATION_PENDING',
                'Ce compte doit être finalisé avec son code d\'invitation.',
                Response::HTTP_FORBIDDEN,
            );
        }

        if ($user->status !== 'active') {
            return $this->error(
                'ACCOUNT_DISABLED',
                'Ce compte est désactivé.',
                Response::HTTP_FORBIDDEN,
            );
        }

        return null;
    }

    private function invalidCredentials(Request $request, ?User $user): JsonResponse
    {
        $this->audit->record('auth.login_failed', $user, $request->ip());

        // Même réponse que le compte existe ou non.
        return $this->error(
            'INVALID_CREDENTIALS',
            'Adresse e-mail ou mot de passe incorrect.',
            Response::HTTP_UNAUTHORIZED,
        );
    }
}

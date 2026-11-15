<?php

namespace App\Http\Controllers\Api\Auth;

use App\Http\Controllers\Api\ApiController;
use App\Models\User;
use App\Services\Auth\AccountService;
use App\Services\Auth\AuditLogger;
use App\Services\Auth\OtpService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * Connexion par code à usage unique, acheminé par e-mail — par SMS seulement
 * pour les comptes dont l'adresse n'est pas routable.
 *
 * Le compte se désigne indifféremment par son adresse ou par son numéro : les
 * deux sont uniques, et le champ phone reste accepté pour les clients déjà
 * déployés.
 *
 * Le parcours OTP émet exactement le même jeton que le parcours mot de passe.
 */
class OtpController extends ApiController
{
    public function __construct(
        private readonly OtpService $otp,
        private readonly AuditLogger $audit,
        private readonly AuthController $auth,
        private readonly AccountService $accounts,
    ) {}

    /**
     * Demande d'un code.
     *
     * La réponse est identique que l'identifiant soit connu ou non, et ne dit
     * pas par quel canal le code est parti : l'API ne doit permettre ni
     * d'énumérer les comptes ni de savoir lesquels ont une adresse joignable.
     */
    public function request(Request $request): JsonResponse
    {
        $data = $request->validate($this->identifierRules());

        $user = $this->account($data);

        if ($user !== null && $user->status === 'active') {
            $channel = $this->otp->send($user);

            $this->audit->record("auth.otp_requested.{$channel}", $user, $request->ip());
        }

        return $this->data([
            'message' => 'Si cet identifiant correspond à un compte actif, un code vient de lui être envoyé.',
            'expires_in' => (int) config('jwt.otp.ttl_minutes') * 60,
        ], Response::HTTP_ACCEPTED);
    }

    /**
     * Vérification du code et émission des jetons.
     */
    public function verify(Request $request): JsonResponse
    {
        $data = $request->validate($this->identifierRules() + [
            'code' => ['required', 'string', 'max:12'],
            'device_id' => ['nullable', 'string', 'max:191'],
        ]);

        $user = $this->account($data);

        if ($user === null || ! $this->otp->verify($user, $data['code'])) {
            $this->audit->record('auth.otp_failed', $user, $request->ip());

            return $this->error(
                'INVALID_OTP',
                'Ce code est invalide ou expiré.',
                Response::HTTP_UNAUTHORIZED,
            );
        }

        if ($refusal = $this->auth->rejectUnavailableAccount($user)) {
            return $refusal;
        }

        return $this->auth->completeLogin($request, $user, 'auth.login_otp');
    }

    /**
     * Compte désigné par une adresse ou par un numéro, tous deux uniques.
     *
     * @param  array<string, mixed>  $data
     */
    private function account(array $data): ?User
    {
        return $this->accounts->byIdentifier((string) ($data['identifiant'] ?? $data['phone'] ?? ''));
    }

    /**
     * @return array<string, list<string>>
     */
    private function identifierRules(): array
    {
        return [
            'identifiant' => ['required_without:phone', 'string', 'max:191'],
            // Champ historique, conservé pour les clients déjà déployés.
            'phone' => ['required_without:identifiant', 'string', 'max:30'],
        ];
    }
}

<?php

namespace App\Http\Controllers\Api\Auth;

use App\Http\Controllers\Api\ApiController;
use App\Services\Auth\AuditLogger;
use App\Services\Auth\EmailChangeService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;
use Symfony\Component\HttpFoundation\Response;

/**
 * Changement de l'adresse e-mail du compte courant, en deux temps.
 *
 * L'adresse porte les codes de connexion : une faute de frappe couperait le
 * compte de son canal, et si l'adresse fautive appartient à quelqu'un d'autre,
 * lui donnerait le compte. Elle n'est donc écrite qu'une fois un code, envoyé à
 * cette seule adresse, présenté en retour.
 */
class EmailChangeController extends ApiController
{
    public function __construct(
        private readonly EmailChangeService $change,
        private readonly AuditLogger $audit,
    ) {}

    /**
     * Ouvre la demande et envoie le code à la nouvelle adresse.
     */
    public function request(Request $request): JsonResponse
    {
        $user = $this->currentUser($request);

        $data = $request->validate([
            'email' => [
                'required', 'email', 'max:191',
                Rule::unique('users', 'email')->ignore($user),
            ],
        ]);

        $requested = $this->change->request($user, $data['email']);

        $this->audit->record('auth.email_change_requested', $user, $request->ip());

        return $this->data([
            'message' => 'Un code de confirmation vient d\'être envoyé à cette adresse.',
            'pending_email' => $requested->email,
            'expires_at' => $requested->expires_at?->toIso8601String(),
        ], Response::HTTP_ACCEPTED);
    }

    /**
     * Confirme la demande et bascule l'address.
     */
    public function confirm(Request $request): JsonResponse
    {
        $user = $this->currentUser($request);

        $data = $request->validate([
            'code' => ['required', 'string', 'max:12'],
        ]);

        $refusal = $this->change->confirm($user, $data['code']);

        if ($refusal !== null) {
            $this->audit->record('auth.email_change_failed', $user, $request->ip());

            return match ($refusal) {
                'NO_PENDING_REQUEST' => $this->error(
                    'NO_PENDING_REQUEST',
                    'Aucun changement d\'adresse n\'est en attente sur ce compte.',
                    Response::HTTP_NOT_FOUND,
                ),
                'EMAIL_UNAVAILABLE' => $this->error(
                    'EMAIL_UNAVAILABLE',
                    'Cette adresse a été prise entre-temps par un autre compte.',
                    Response::HTTP_CONFLICT,
                ),
                default => $this->error(
                    'INVALID_CODE',
                    'Ce code est invalide ou expiré.',
                    Response::HTTP_UNAUTHORIZED,
                ),
            };
        }

        $this->audit->record('auth.email_changed', $user, $request->ip());

        return $this->data($user->refresh());
    }

    /**
     * Abandonne la demande en cours.
     */
    public function cancel(Request $request): JsonResponse
    {
        $user = $this->currentUser($request);

        $this->change->cancel($user);

        $this->audit->record('auth.email_change_cancelled', $user, $request->ip());

        return $this->noContent();
    }
}

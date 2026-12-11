<?php

namespace App\Exceptions;

use App\Exceptions\Domain\DomainFailure;
use Illuminate\Auth\Access\AuthorizationException;
use Illuminate\Auth\AuthenticationException;
use Illuminate\Database\Eloquent\ModelNotFoundException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\ValidationException;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\HttpKernel\Exception\HttpExceptionInterface;
use Throwable;

/**
 * Traduit les exceptions du framework dans l'enveloppe d'erreur du projet.
 *
 * Les contrôleurs renvoient { "error": { "code", "message", "details"? } }, mais
 * une validation, une route inconnue ou un verbe interdit sortaient avec la
 * forme par défaut de Laravel, { "message", "errors" }. Les clients avaient donc
 * deux formats à gérer selon l'origine de l'erreur ; il n'y en a plus qu'un.
 */
class ApiExceptionRenderer
{
    /**
     * Codes d'erreur associés aux statuts HTTP que l'API sait produire.
     */
    private const CODES = [
        Response::HTTP_BAD_REQUEST => 'BAD_REQUEST',
        Response::HTTP_UNAUTHORIZED => 'AUTHENTICATION_REQUIRED',
        Response::HTTP_FORBIDDEN => 'FORBIDDEN',
        Response::HTTP_NOT_FOUND => 'RESOURCE_NOT_FOUND',
        Response::HTTP_METHOD_NOT_ALLOWED => 'METHOD_NOT_ALLOWED',
        Response::HTTP_CONFLICT => 'RESOURCE_CONFLICT',
        Response::HTTP_REQUEST_ENTITY_TOO_LARGE => 'PAYLOAD_TOO_LARGE',
        Response::HTTP_UNPROCESSABLE_ENTITY => 'UNPROCESSABLE_ENTITY',
        Response::HTTP_TOO_MANY_REQUESTS => 'TOO_MANY_REQUESTS',
    ];

    public static function render(Throwable $exception, Request $request): JsonResponse
    {
        // Refus de la couche métier : elle porte son code et son message, le
        // statut vient de la nature du refus.
        if ($exception instanceof DomainFailure) {
            return self::envelope(
                $exception->errorCode,
                $exception->getMessage(),
                $exception->status(),
                $exception->details,
            );
        }

        if ($exception instanceof ValidationException) {
            return self::envelope(
                'VALIDATION_FAILED',
                'Les données envoyées sont invalides.',
                $exception->status,
                $exception->errors(),
            );
        }

        if ($exception instanceof AuthenticationException) {
            return self::envelope(
                'AUTHENTICATION_REQUIRED',
                'Authentification requise.',
                Response::HTTP_UNAUTHORIZED,
            );
        }

        if ($exception instanceof AuthorizationException) {
            return self::envelope(
                'FORBIDDEN',
                "Votre rôle ne permet pas d'accéder à cette ressource.",
                Response::HTTP_FORBIDDEN,
            );
        }

        // Une ressource introuvable ne dit pas laquelle : la classe du modèle
        // renseignerait sur le schéma, et sur l'existence d'un identifiant.
        if ($exception instanceof ModelNotFoundException) {
            return self::envelope(
                'RESOURCE_NOT_FOUND',
                'Cette ressource est introuvable.',
                Response::HTTP_NOT_FOUND,
            );
        }

        if ($exception instanceof HttpExceptionInterface) {
            $period = $exception->getStatusCode();

            return self::envelope(
                self::CODES[$period] ?? 'HTTP_ERROR',
                self::message($exception->getMessage(), $period),
                $period,
                headers: $exception->getHeaders(),
            );
        }

        // Erreur non prévue : le détail n'est exposé qu'en débogage.
        return self::envelope(
            'SERVER_ERROR',
            'Une erreur inattendue est survenue.',
            Response::HTTP_INTERNAL_SERVER_ERROR,
            config('app.debug') ? [
                'exception' => $exception::class,
                'message' => $exception->getMessage(),
                'file' => $exception->getFile().':'.$exception->getLine(),
            ] : [],
        );
    }

    /**
     * Les abort() du code portent un message utile ; les exceptions du
     * framework arrivent avec un message vide ou technique.
     */
    private static function message(string $message, int $period): string
    {
        if ($message !== '' && ! str_contains($message, 'No query results') && $message !== 'Too Many Attempts.') {
            return $message;
        }

        return match ($period) {
            Response::HTTP_UNAUTHORIZED => 'Authentification requise.',
            Response::HTTP_FORBIDDEN => "Votre rôle ne permet pas d'accéder à cette ressource.",
            Response::HTTP_NOT_FOUND => 'Cette ressource est introuvable.',
            Response::HTTP_METHOD_NOT_ALLOWED => "Cette méthode HTTP n'est pas autorisée sur cette route.",
            Response::HTTP_TOO_MANY_REQUESTS => 'Trop de requêtes, réessayez dans un instant.',
            default => 'La requête ne peut pas être traitée.',
        };
    }

    /**
     * @param  array<string, mixed>  $details
     * @param  array<string, string>  $headers
     */
    private static function envelope(
        string $code,
        string $message,
        int $period,
        array $details = [],
        array $headers = [],
    ): JsonResponse {
        $error = ['code' => $code, 'message' => $message];

        if ($details !== []) {
            $error['details'] = $details;
        }

        return response()->json(['error' => $error], $period, $headers);
    }
}

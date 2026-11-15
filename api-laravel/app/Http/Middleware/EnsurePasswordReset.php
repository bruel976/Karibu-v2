<?php

namespace App\Http\Middleware;

use App\Models\User;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * Bloque un compte tant que son mot de passe n'a pas été renouvelé.
 *
 * password_reset_required était jusqu'ici purement déclaratif : le drapeau
 * était renvoyé au client, qui restait libre de l'ignorer et de travailler
 * normalement. Une rotation imposée n'imposait donc rien. Le contrôle est
 * désormais porté par le serveur, et seules les routes qui permettent d'en
 * sortir restent ouvertes.
 */
class EnsurePasswordReset
{
    /**
     * Routes accessibles malgré le drapeau : celles qui mènent au changement de
     * mot de passe, et celles qui ne dépendent pas d'un compte.
     */
    private const OPEN_ROUTES = [
        'api/health',
        'api/forfaits/public',
        'api/auth/login',
        'api/auth/refresh',
        'api/auth/logout',
        'api/auth/me',
        'api/auth/permissions',
        'api/auth/change-password',
        'api/auth/otp/*',
        'api/auth/invitation/accept',
    ];

    public function handle(Request $request, Closure $next): Response
    {
        $user = $request->user();

        if (! $user instanceof User || ! $user->password_reset_required) {
            return $next($request);
        }

        if ($request->is(...self::OPEN_ROUTES)) {
            return $next($request);
        }

        return response()->json([
            'error' => [
                'code' => 'PASSWORD_RESET_REQUIRED',
                'message' => 'Ce compte doit renouveler son mot de passe avant de continuer.',
            ],
        ], Response::HTTP_FORBIDDEN);
    }
}

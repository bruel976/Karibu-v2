<?php

namespace App\Http\Middleware;

use App\Models\Permission;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * Protège une route par une ou plusieurs autorisations de la matrice.
 *
 * Usage : ->middleware('permission:pointages.record')
 *         ->middleware('permission:invoices.list,admin.invoices.list')
 *
 * Plusieurs autorisations sont traitées en « au moins une ». Les autorisations
 * marquées publiques dans la matrice passent sans authentification.
 */
class EnsurePermission
{
    public function handle(Request $request, Closure $next, string ...$permissions): Response
    {
        foreach ($permissions as $permission) {
            if (Permission::isPublic($permission)) {
                return $next($request);
            }
        }

        $user = $request->user();

        if ($user === null) {
            return response()->json([
                'error' => [
                    'code' => 'AUTHENTICATION_REQUIRED',
                    'message' => 'Authentification requise.',
                ],
            ], Response::HTTP_UNAUTHORIZED);
        }

        foreach ($permissions as $permission) {
            if ($user->hasPermission($permission)) {
                return $next($request);
            }
        }

        return response()->json([
            'error' => [
                'code' => 'FORBIDDEN',
                'message' => "Votre rôle ne permet pas d'accéder à cette ressource.",
                'details' => ['permissions' => array_values($permissions)],
            ],
        ], Response::HTTP_FORBIDDEN);
    }
}

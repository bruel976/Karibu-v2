<?php

namespace App\Http\Middleware;

use App\Services\Tenants\OptionAvailability;
use App\Support\Context;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * Exige qu'une option soit disponible pour le tenant de la requête.
 *
 * S'applique après le middleware permission : les droits disent QUI peut
 * appeler la route, l'option dit si le tenant a SOUSCRIT la fonctionnalité. Ce
 * sont deux questions distinctes, et un tenant_admin en règle sur un forfait
 * qui n'inclut pas les rapports avancés doit obtenir un refus qui le dise.
 *
 * Aucun tenant résoluble — un super_admin qui n'a pas désigné sa cible — laisse
 * passer : la couche métier refusera avec TENANT_REQUIRED, ce qui est un
 * diagnostic plus utile qu'un refus portant sur une option.
 */
class EnsureOption
{
    public function __construct(private readonly OptionAvailability $options) {}

    public function handle(Request $request, Closure $next, string $slug): Response
    {
        $tenantId = Context::from($request)->tenantForRead();

        if ($tenantId === null) {
            return $next($request);
        }

        if (! $this->options->isAvailable($tenantId, $slug)) {
            return response()->json([
                'error' => [
                    'code' => 'OPTION_NOT_AVAILABLE',
                    'message' => "L'option « {$slug} » n'est pas comprise dans votre forfait, ou a été désactivée.",
                    'details' => ['option' => $slug],
                ],
            ], Response::HTTP_FORBIDDEN);
        }

        return $next($request);
    }
}

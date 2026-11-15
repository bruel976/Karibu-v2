<?php

use App\Exceptions\ApiExceptionRenderer;
use App\Http\Middleware\EnsureOption;
use App\Http\Middleware\EnsurePasswordReset;
use App\Http\Middleware\EnsurePermission;
use Illuminate\Foundation\Application;
use Illuminate\Foundation\Configuration\Exceptions;
use Illuminate\Foundation\Configuration\Middleware;
use Illuminate\Http\Request;

return Application::configure(basePath: dirname(__DIR__))
    ->withRouting(
        web: __DIR__.'/../routes/web.php',
        api: __DIR__.'/../routes/api.php',
        commands: __DIR__.'/../routes/console.php',
        health: '/up',
    )
    ->withMiddleware(function (Middleware $middleware): void {
        // Autorisations issues de la matrice rôles/permissions.
        $middleware->alias([
            'permission' => EnsurePermission::class,
            // Souscription : ce que le forfait du tenant comprend, par
            // opposition à ce que son rôle l'autorise à faire.
            'option' => EnsureOption::class,
        ]);

        // L'API est servie derrière un reverse proxy : sans proxies de
        // confiance, toutes les requêtes portent l'IP du proxy, ce qui range
        // tous les clients dans le même seau de limitation de débit et rend
        // l'IP du journal d'audit inutilisable. TRUSTED_PROXIES accepte une
        // liste d'IP ou de CIDR séparés par des virgules, ou * derrière un
        // proxy qui est le seul chemin d'accès à l'application.
        $proxies = trim((string) env('TRUSTED_PROXIES', '*'));

        if ($proxies !== '') {
            $middleware->trustProxies(at: $proxies === '*' ? '*' : array_map('trim', explode(',', $proxies)));
        }

        // Limitation de débit de toutes les routes d'API : les routes
        // d'authentification gardent en plus leur propre plafond, plus strict.
        $middleware->throttleApi('api');

        // Rotation de mot de passe imposée : appliquée à tout le groupe plutôt
        // que route par route, pour qu'aucune ne puisse être oubliée.
        $middleware->api(append: [EnsurePasswordReset::class]);
    })
    ->withExceptions(function (Exceptions $exceptions): void {
        $exceptions->shouldRenderJsonWhen(
            fn (Request $request) => $request->is('api/*'),
        );

        // Enveloppe d'erreur unique : les erreurs du framework prennent la même
        // forme que celles des contrôleurs.
        $exceptions->render(
            fn (Throwable $exception, Request $request) => $request->is('api/*')
                ? ApiExceptionRenderer::render($exception, $request)
                : null,
        );
    })->create();

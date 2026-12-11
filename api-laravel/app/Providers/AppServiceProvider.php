<?php

namespace App\Providers;

use App\Contracts\SmsSender;
use App\Models\Permission;
use App\Models\User;
use App\Services\Auth\TokenService;
use App\Services\Platform\ProductionMailGuard;
use App\Services\Sms\LogSmsSender;
use Illuminate\Cache\RateLimiting\Limit;
use Illuminate\Contracts\Auth\Authenticatable;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Gate;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    /**
     * Register any application services.
     */
    public function register(): void
    {
        // Canal SMS de développement : remplacer par une implémentation
        // opérateur avant la mise en production.
        $this->app->bind(SmsSender::class, LogSmsSender::class);
    }

    /**
     * Bootstrap any application services.
     */
    public function boot(): void
    {
        $this->app->make(ProductionMailGuard::class)
            ->assertConfigured($this->app->environment('production'));

        $this->registerJwtGuard();
        $this->registerAuthorization();
        $this->registerRateLimits();
    }

    /**
     * Plafond de débit du groupe api, appliqué par throttleApi() dans
     * bootstrap/app.php.
     *
     * Un utilisateur authentifié est compté sur son identifiant : à Mayotte, un
     * tenant entier peut sortir derrière la même adresse, et un compteur par IP
     * ferait que ses employés se bloqueraient les uns les autres. Les requêtes
     * anonymes, elles, n'ont que l'IP comme point d'appui.
     */
    private function registerRateLimits(): void
    {
        RateLimiter::for('api', function (Request $request): Limit {
            $user = $request->user();

            if ($user === null) {
                return Limit::perMinute((int) config('api.debit.anonyme'))->by((string) $request->ip());
            }

            return Limit::perMinute((int) config('api.debit.authentifie'))
                ->by((string) $user->getAuthIdentifier());
        });
    }

    /**
     * Garde d'API sans état : l'utilisateur est porté par le JWT de l'en-tête
     * Authorization: Bearer. Déclaré comme garde par défaut dans config/auth.php.
     */
    private function registerJwtGuard(): void
    {
        Auth::viaRequest('jwt', function (Request $request): ?User {
            $token = $request->bearerToken();

            if ($token === null || $token === '') {
                return null;
            }

            $tokens = $this->app->make(TokenService::class);
            $user = $tokens->userFromToken($token);

            // Session d'usurpation : on retient qui agit réellement, pour que le
            // journal d'audit puisse l'attribuer.
            if ($user !== null) {
                $payload = $tokens->decode($token);
                $request->attributes->set('impersonated_by', $payload->act ?? null);
            }

            return $user;
        });
    }

    /**
     * Branche la matrice rôles/permissions sur les Gates.
     *
     * Toute ability qui correspond à un slug de la matrice est tranchée par le
     * rôle de l'utilisateur : $user->can('payroll.exports.run'),
     * Gate::authorize(...) et le middleware can: fonctionnent sans avoir à
     * déclarer les cinquante abilities une par une.
     *
     * Les abilities inconnues de la matrice renvoient null pour laisser les
     * Policies décider. Il n'y a volontairement aucun contournement global pour
     * le super_admin : la matrice lui refuse par exemple la configuration des
     * webhooks d'un tenant.
     */
    private function registerAuthorization(): void
    {
        Gate::before(function (Authenticatable $user, string $ability): ?bool {
            if (! Permission::isKnown($ability)) {
                return null;
            }

            return $user instanceof User && $user->hasPermission($ability);
        });
    }
}

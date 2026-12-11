<?php

use App\Http\Controllers\Api\AuditLogController;
use App\Http\Controllers\Api\Auth\AuthController;
use App\Http\Controllers\Api\Auth\EmailChangeController;
use App\Http\Controllers\Api\Auth\InvitationAcceptanceController;
use App\Http\Controllers\Api\Auth\OtpController;
use App\Http\Controllers\Api\BeneficiaryController;
use App\Http\Controllers\Api\ExportProfileController;
use App\Http\Controllers\Api\GdprRequestController;
use App\Http\Controllers\Api\InvitationController;
use App\Http\Controllers\Api\InvoiceController;
use App\Http\Controllers\Api\InvoiceLineController;
use App\Http\Controllers\Api\PayrollAllocationController;
use App\Http\Controllers\Api\PayrollExportController;
use App\Http\Controllers\Api\PayrollItemController;
use App\Http\Controllers\Api\PayrollItemMappingController;
use App\Http\Controllers\Api\PayrollLineController;
use App\Http\Controllers\Api\PayrollPeriodController;
use App\Http\Controllers\Api\PermissionController;
use App\Http\Controllers\Api\PlanController;
use App\Http\Controllers\Api\PlanOptionController;
use App\Http\Controllers\Api\PlatformDashboardController;
use App\Http\Controllers\Api\PlatformOptionController;
use App\Http\Controllers\Api\PlatformSettingsController;
use App\Http\Controllers\Api\PointageAnomalyController;
use App\Http\Controllers\Api\PointageSessionController;
use App\Http\Controllers\Api\ReportController;
use App\Http\Controllers\Api\RoleController;
use App\Http\Controllers\Api\SubscriptionController;
use App\Http\Controllers\Api\TenantController;
use App\Http\Controllers\Api\TenantDisabledOptionController;
use App\Http\Controllers\Api\TenantPayrollFileController;
use App\Http\Controllers\Api\UserController;
use App\Http\Controllers\Api\UserGdprConsentController;
use App\Http\Controllers\Api\UserRefreshTokenController;
use App\Http\Controllers\Api\WebhookDeliveryController;
use App\Http\Controllers\Api\WebhookSubscriptionController;
use App\Models\Tenant;
use Illuminate\Support\Facades\Route;

/*
|--------------------------------------------------------------------------
| Routes d'API
|--------------------------------------------------------------------------
|
| Chaque route porte l'autorisation de la matrice qui la protège
| (docs/permissions-matrix-conception.json). Le middleware permission refuse les
| requêtes anonymes avec un 401 et les rôles insuffisants avec un 403 ; les
| autorisations marquées publiques passent sans authentification.
|
| Le cloisonnement multi-tenant est assuré par le trait BelongsToTenant côté
| modèles et par limiterAuTenant() côté contrôleurs.
|
*/

// --- Ressources publiques ------------------------------------------------

Route::middleware('permission:health.view')->get('health', fn () => response()->json([
    'data' => ['status' => 'up', 'time' => now()->toIso8601String()],
]));

Route::middleware('permission:plans.public.view')
    ->get('plans/public', [PlanController::class, 'publicPlans']);

Route::middleware('permission:admin.settings.public.view')
    ->get('admin/settings/public', [PlatformSettingsController::class, 'publicSettings']);

// --- Authentification (routes publiques) --------------------------------
//
// Les deux parcours, mot de passe et OTP, émettent le même jeton d'accès. Les
// limites de débit sont par IP et par minute.

Route::prefix('auth')->group(function () {
    Route::post('login', [AuthController::class, 'login'])->middleware('throttle:10,1,auth-login');
    Route::post('refresh', [AuthController::class, 'refresh'])->middleware('throttle:30,1,auth-refresh');

    Route::post('otp/request', [OtpController::class, 'request'])->middleware('throttle:5,1,otp-request');
    Route::post('otp/verify', [OtpController::class, 'verify'])->middleware('throttle:10,1,otp-verify');

    Route::post('invitation/accept', [InvitationAcceptanceController::class, 'accept'])
        ->middleware('throttle:10,1,invitation-accept');
});

// --- Compte de l'utilisateur courant ------------------------------------

Route::prefix('auth')->middleware('permission:auth.account')->group(function () {
    Route::get('me', [AuthController::class, 'me']);
    Route::post('logout', [AuthController::class, 'logout']);
    Route::post('change-password', [AuthController::class, 'changePassword']);
    Route::patch('profile', [AuthController::class, 'profile']);

    // L'adresse e-mail porte les codes de connexion : elle change en deux
    // temps, un code étant envoyé à la seule nouvelle adresse.
    Route::post('email', [EmailChangeController::class, 'request'])->middleware('throttle:5,1,email-change-request');
    Route::post('email/confirm', [EmailChangeController::class, 'confirm'])->middleware('throttle:10,1,email-change-confirm');
    Route::delete('email', [EmailChangeController::class, 'cancel']);

    Route::get('permissions', [PermissionController::class, 'mine']);
    Route::get('sessions', [UserRefreshTokenController::class, 'index']);
    Route::delete('sessions', [UserRefreshTokenController::class, 'destroyAll']);
    Route::delete('sessions/{token}', [UserRefreshTokenController::class, 'destroy']);
});

Route::prefix('gdpr')->middleware('permission:gdpr.revoke-consent')->group(function () {
    Route::get('consent', [UserGdprConsentController::class, 'show']);
    Route::put('consent', [UserGdprConsentController::class, 'store']);
    Route::delete('consent', [UserGdprConsentController::class, 'destroy']);
});

// --- Forfaits ------------------------------------------------------------

Route::prefix('plans')->group(function () {
    Route::middleware('permission:plans.list')->group(function () {
        Route::get('/', [PlanController::class, 'index']);
        Route::get('{plan}', [PlanController::class, 'show']);
    });

    Route::middleware('permission:plans.manage')->group(function () {
        Route::post('/', [PlanController::class, 'store']);
        Route::patch('{plan}', [PlanController::class, 'update']);
        Route::delete('{plan}', [PlanController::class, 'destroy']);

        Route::get('{plan}/options', [PlanOptionController::class, 'index']);
        Route::post('{plan}/options', [PlanOptionController::class, 'store']);
        Route::put('{plan}/options', [PlanOptionController::class, 'sync']);
        Route::delete('{plan}/options/{optionSlug}', [PlanOptionController::class, 'destroy']);
    });
});

// --- Plateforme (super_admin) -------------------------------------------

Route::prefix('admin')->group(function () {
    Route::middleware('permission:admin.dashboard')->group(function () {
        Route::get('dashboard', [PlatformDashboardController::class, 'overview']);
        Route::get('analytics/mrr', [PlatformDashboardController::class, 'mrr']);
        Route::get('analytics/plan-distribution', [PlatformDashboardController::class, 'planDistribution']);
    });

    Route::get('tenants', [TenantController::class, 'index'])->middleware('permission:tenants.view');
    Route::get('tenants/{tenant}', [TenantController::class, 'show'])->middleware('permission:tenants.view');

    Route::middleware('permission:tenants.manage')->group(function () {
        Route::post('tenants', [TenantController::class, 'store']);
        Route::patch('tenants/{tenant}', [TenantController::class, 'update']);
        Route::delete('tenants/{tenant}', [TenantController::class, 'destroy']);
        Route::post('tenants/{tenant}/restore', [TenantController::class, 'restore']);
        Route::post('tenants/{tenant}/anonymize', [TenantController::class, 'anonymize']);
        Route::post('tenants/{tenant}/impersonate', [TenantController::class, 'impersonate']);
    });

    Route::middleware('permission:platform-options.manage')->group(function () {
        Route::get('platform-options', [PlatformOptionController::class, 'index']);
        Route::post('platform-options', [PlatformOptionController::class, 'store']);
        Route::get('platform-options/{platformOption}', [PlatformOptionController::class, 'show']);
        Route::patch('platform-options/{platformOption}', [PlatformOptionController::class, 'update']);
        Route::delete('platform-options/{platformOption}', [PlatformOptionController::class, 'destroy']);
    });

    Route::middleware('permission:admin.subscriptions.manage')->group(function () {
        // Déclarés avant subscriptions/{subscription}, sinon capturés comme un identifiant.
        Route::get('subscriptions/stats', [SubscriptionController::class, 'stats']);
        Route::get('subscriptions/expiring', [SubscriptionController::class, 'expiring']);

        // Le cycle de vie se pilote par tenant, pas par abonnement : c'est le
        // tenant que l'exploitant connaît, et son abonnement courant qui bouge.
        Route::get('subscriptions/tenant/{tenant}', [SubscriptionController::class, 'forTenant']);
        Route::patch('subscriptions/tenant/{tenant}/plan', [SubscriptionController::class, 'changePlan']);
        Route::patch('subscriptions/tenant/{tenant}/renew', [SubscriptionController::class, 'renew']);
        Route::patch('subscriptions/tenant/{tenant}/suspend', [SubscriptionController::class, 'suspend']);
        Route::patch('subscriptions/tenant/{tenant}/reactivate', [SubscriptionController::class, 'reactivate']);

        Route::get('subscriptions', [SubscriptionController::class, 'index']);
        Route::post('subscriptions', [SubscriptionController::class, 'store']);
        Route::get('subscriptions/{subscription}', [SubscriptionController::class, 'show']);
        Route::patch('subscriptions/{subscription}', [SubscriptionController::class, 'update']);
        Route::delete('subscriptions/{subscription}', [SubscriptionController::class, 'destroy']);
    });

    // La matrice n'a pas de ligne pour l'écriture des factures : on retient le
    // seul droit factures réservé au super_admin.
    Route::middleware('permission:admin.invoices.list')->group(function () {
        Route::get('invoices', [InvoiceController::class, 'index']);
        Route::post('invoices', [InvoiceController::class, 'store']);
        Route::patch('invoices/{invoice}', [InvoiceController::class, 'update']);
        Route::delete('invoices/{invoice}', [InvoiceController::class, 'destroy']);

        // Bascule en impayé : geste de la plateforme, comme l'émission d'une
        // facture. Le règlement, lui, appartient au tenant.
        Route::post('invoices/{invoice}/overdue', [InvoiceController::class, 'markOverdue']);

        Route::post('invoices/{invoice}/lines', [InvoiceLineController::class, 'store']);
        Route::patch('invoices/{invoice}/lines/{line}', [InvoiceLineController::class, 'update']);
        Route::delete('invoices/{invoice}/lines/{line}', [InvoiceLineController::class, 'destroy']);
    });

    // Journal d'audit : lecture seule.
    Route::middleware('permission:admin.audit.view')->group(function () {
        Route::get('audit', [AuditLogController::class, 'index']);
        Route::get('audit/{auditLog}', [AuditLogController::class, 'show']);
    });

    Route::prefix('gdpr')->group(function () {
        Route::middleware('permission:admin.gdpr.requests.list')->group(function () {
            Route::get('requests', [GdprRequestController::class, 'index']);
            Route::get('requests/{request}', [GdprRequestController::class, 'show']);
            Route::get('requests/{request}/download', [GdprRequestController::class, 'download']);
        });

        Route::middleware('permission:admin.gdpr.user-data')->group(function () {
            Route::post('requests', [GdprRequestController::class, 'store']);
            Route::patch('requests/{request}', [GdprRequestController::class, 'update']);
            Route::delete('requests/{request}', [GdprRequestController::class, 'destroy']);
        });
    });

    Route::middleware('permission:admin.settings.manage')->group(function () {
        Route::get('settings', [PlatformSettingsController::class, 'show']);
        Route::put('settings', [PlatformSettingsController::class, 'update']);
        Route::post('settings/test-email', [PlatformSettingsController::class, 'testEmail'])
            ->middleware('throttle:5,1,settings-test-email');

        // Rôles et autorisations : lecture seule, la matrice est la source de vérité.
        Route::get('roles', [RoleController::class, 'index']);
        Route::get('roles/{role}', [RoleController::class, 'show']);
        Route::get('permissions', [PermissionController::class, 'index']);
        Route::get('permissions/{permission}', [PermissionController::class, 'show']);
    });
});

// --- Backoffice du tenant -----------------------------------------------

Route::prefix('tenant')->group(function () {
    // Rapports de pointages : le mensuel est rendu dans la requête, la plage
    // libre passe par la file et son avancement est interrogé.
    Route::prefix('reports')->middleware('permission:reports.generate')->group(function () {
        Route::get('monthly', [ReportController::class, 'monthly'])
            ->middleware('option:pdf_export');
        Route::post('/', [ReportController::class, 'store'])
            ->middleware('option:advanced_reports');
        Route::get('{job}/status', [ReportController::class, 'status']);
        Route::get('{job}/download', [ReportController::class, 'download']);
    });

    Route::get('settings', [TenantController::class, 'settings'])
        ->middleware('permission:tenant.settings.view');
    Route::patch('settings', [TenantController::class, 'updateSettings'])
        ->middleware('permission:tenant.settings.update');

    Route::get('subscription', [SubscriptionController::class, 'index'])
        ->middleware('permission:tenant.subscription.view');

    Route::get('dashboard', [TenantController::class, 'dashboard'])
        ->middleware('permission:tenant.dashboard');

    Route::get('logo', [TenantController::class, 'logo'])
        ->middleware('permission:tenant.logo.view');
    Route::put('logo', [TenantController::class, 'updateLogo'])
        ->middleware('permission:tenant.logo.manage');
    Route::delete('logo', [TenantController::class, 'deleteLogo'])
        ->middleware('permission:tenant.logo.manage');

    // La clé d'API n'est montrée qu'à sa génération : seul son hash est conservé.
    Route::middleware('permission:tenant.api-key.manage')->group(function () {
        Route::get('api-key', [TenantController::class, 'apiKey']);
        Route::post('api-key', [TenantController::class, 'generateApiKey']);
        Route::delete('api-key', [TenantController::class, 'revokeApiKey']);
    });

    Route::middleware('permission:tenant.options.manage')->group(function () {
        Route::get('options', [TenantDisabledOptionController::class, 'index']);
        Route::post('options', [TenantDisabledOptionController::class, 'store']);
        Route::put('options', [TenantDisabledOptionController::class, 'sync']);
        Route::delete('options/{optionSlug}', [TenantDisabledOptionController::class, 'destroy']);
    });

    Route::get('payroll-files', [TenantPayrollFileController::class, 'index'])
        ->middleware('permission:tenant.settings.view');
    Route::get('payroll-files/{file}', [TenantPayrollFileController::class, 'show'])
        ->middleware('permission:tenant.settings.view');

    Route::middleware('permission:tenant.settings.update')->group(function () {
        Route::post('payroll-files', [TenantPayrollFileController::class, 'store']);
        Route::patch('payroll-files/{file}', [TenantPayrollFileController::class, 'update']);
        Route::delete('payroll-files/{file}', [TenantPayrollFileController::class, 'destroy']);
    });

    // Équipe : les slugs employees.* et team.manage couvrent les mêmes rôles,
    // la double autorisation documente l'intention de chaque verbe.
    Route::prefix('team')->group(function () {
        Route::get('/', [UserController::class, 'index'])
            ->middleware('permission:team.manage,employees.list');
        Route::get('{user}', [UserController::class, 'show'])
            ->middleware('permission:team.manage,employees.list');
        Route::post('/', [UserController::class, 'store'])
            ->middleware('permission:team.manage,employees.create');
        Route::patch('{user}', [UserController::class, 'update'])
            ->middleware('permission:team.manage,employees.update');
        Route::delete('{user}', [UserController::class, 'destroy'])
            ->middleware('permission:team.manage,employees.delete');
        Route::delete('{user}/hard', [UserController::class, 'hardDestroy'])
            ->middleware('permission:team.manage,employees.delete');
    });

    Route::middleware('permission:team.manage,employees.create')->group(function () {
        Route::get('invitations', [InvitationController::class, 'index']);
        Route::post('invitations', [InvitationController::class, 'store']);
        Route::get('invitations/{invitation}', [InvitationController::class, 'show']);
        Route::delete('invitations/{invitation}', [InvitationController::class, 'destroy']);
    });

    Route::prefix('beneficiaries')->group(function () {
        Route::get('/', [BeneficiaryController::class, 'index'])
            ->middleware('permission:beneficiaries.list');
        Route::get('{beneficiary}', [BeneficiaryController::class, 'show'])
            ->middleware('permission:beneficiaries.list');

        Route::put('{beneficiary}/signature', [BeneficiaryController::class, 'signature'])
            ->middleware('permission:beneficiaries.signature');

        Route::middleware('permission:beneficiaries.manage')->group(function () {
            Route::post('/', [BeneficiaryController::class, 'store']);
            Route::patch('{beneficiary}', [BeneficiaryController::class, 'update']);
            Route::delete('{beneficiary}', [BeneficiaryController::class, 'destroy']);
        });
    });

    Route::prefix('payroll')->group(function () {
        Route::middleware('permission:payroll.items.manage')->group(function () {
            Route::get('items', [PayrollItemController::class, 'index']);
            Route::post('items', [PayrollItemController::class, 'store']);
            Route::get('items/{item}', [PayrollItemController::class, 'show']);
            Route::patch('items/{item}', [PayrollItemController::class, 'update']);
            Route::delete('items/{item}', [PayrollItemController::class, 'destroy']);
        });

        Route::middleware('permission:payroll.mappings.manage')->group(function () {
            Route::get('mappings', [PayrollItemMappingController::class, 'index']);
            Route::post('mappings', [PayrollItemMappingController::class, 'store']);
            Route::get('mappings/{mapping}', [PayrollItemMappingController::class, 'show']);
            Route::patch('mappings/{mapping}', [PayrollItemMappingController::class, 'update']);
            Route::delete('mappings/{mapping}', [PayrollItemMappingController::class, 'destroy']);
        });

        Route::middleware('permission:payroll.periods.manage')->group(function () {
            Route::get('periods', [PayrollPeriodController::class, 'index']);
            Route::post('periods', [PayrollPeriodController::class, 'store']);
            Route::get('periods/{period}', [PayrollPeriodController::class, 'show']);
            Route::put('periods/{period}', [PayrollPeriodController::class, 'update']);
            Route::delete('periods/{period}', [PayrollPeriodController::class, 'destroy']);
        });

        Route::middleware('permission:payroll.profiles.manage')->group(function () {
            // Avant profiles/{profile}, sinon « templates » serait pris pour un identifiant.
            Route::get('profiles/templates', [ExportProfileController::class, 'templates']);

            Route::get('profiles', [ExportProfileController::class, 'index']);
            Route::post('profiles', [ExportProfileController::class, 'store']);
            Route::get('profiles/{profile}', [ExportProfileController::class, 'show']);
            Route::patch('profiles/{profile}', [ExportProfileController::class, 'update']);
            Route::delete('profiles/{profile}', [ExportProfileController::class, 'destroy']);
        });

        Route::post('exports', [PayrollExportController::class, 'store'])
            ->middleware('permission:payroll.exports.run');

        // Ventilation : l'aperçu ne touche à rien, la génération fige.
        Route::get('allocation', [PayrollAllocationController::class, 'preview'])
            ->middleware('permission:payroll.allocation.view');
        Route::post('lines/generate', [PayrollAllocationController::class, 'generate'])
            ->middleware('permission:payroll.lines.generate');

        Route::get('lines', [PayrollLineController::class, 'index'])
            ->middleware('permission:payroll.lines.list');
        Route::get('lines/{line}', [PayrollLineController::class, 'show'])
            ->middleware('permission:payroll.lines.list');

        Route::middleware('permission:payroll.lines.generate')->group(function () {
            Route::post('lines', [PayrollLineController::class, 'store']);
            Route::patch('lines/{line}', [PayrollLineController::class, 'update']);
            Route::delete('lines/{line}', [PayrollLineController::class, 'destroy']);
        });
    });

    // Webhooks : la matrice les réserve au tenant_admin, le super_admin n'y a pas accès.
    Route::middleware('permission:tenant.webhooks.manage')->group(function () {
        Route::get('webhooks', [WebhookSubscriptionController::class, 'index']);
        Route::post('webhooks', [WebhookSubscriptionController::class, 'store']);
        Route::get('webhooks/{webhook}', [WebhookSubscriptionController::class, 'show']);
        Route::patch('webhooks/{webhook}', [WebhookSubscriptionController::class, 'update']);
        Route::delete('webhooks/{webhook}', [WebhookSubscriptionController::class, 'destroy']);
        Route::post('webhooks/{webhook}/secret', [WebhookSubscriptionController::class, 'regenerateSecret']);

        // Journal de livraison : lecture seule.
        Route::get('webhooks/{webhook}/deliveries', [WebhookDeliveryController::class, 'index']);
        Route::get('webhooks/{webhook}/deliveries/{delivery}', [WebhookDeliveryController::class, 'show']);
    });
});

// --- Pointages ----------------------------------------------------------

Route::prefix('pointages')->group(function () {
    Route::get('mine', [PointageSessionController::class, 'mine'])
        ->middleware('permission:pointages.view-own');

    Route::post('arrival', [PointageSessionController::class, 'arrival'])
        ->middleware('permission:pointages.record');
    Route::post('departure', [PointageSessionController::class, 'departureForActor'])
        ->middleware('permission:pointages.record');
    Route::post('{pointage}/departure', [PointageSessionController::class, 'departure'])
        ->middleware('permission:pointages.record');

    Route::get('/', [PointageSessionController::class, 'index'])
        ->middleware('permission:pointages.list');

    // Un employé accède à sa propre fiche, le contrôleur vérifie la propriété.
    Route::get('{pointage}', [PointageSessionController::class, 'show'])
        ->middleware('permission:pointages.list,pointages.view-own');

    // La matrice n'a pas de ligne pour la correction d'un pointage : on retient
    // le droit d'administration des pointages.
    Route::middleware('permission:pointages.list')->group(function () {
        Route::post('/', [PointageSessionController::class, 'store']);
        Route::patch('{pointage}', [PointageSessionController::class, 'update']);
        Route::delete('{pointage}', [PointageSessionController::class, 'destroy']);

        Route::get('{pointage}/anomalies', [PointageAnomalyController::class, 'index']);
        Route::post('{pointage}/anomalies', [PointageAnomalyController::class, 'store']);
        Route::get('{pointage}/anomalies/{anomaly}', [PointageAnomalyController::class, 'show']);
        Route::patch('{pointage}/anomalies/{anomaly}', [PointageAnomalyController::class, 'update']);
        Route::delete('{pointage}/anomalies/{anomaly}', [PointageAnomalyController::class, 'destroy']);
        Route::post('{pointage}/anomalies/{anomaly}/resolve', [PointageAnomalyController::class, 'resolve']);
    });
});

// --- Factures du tenant -------------------------------------------------

Route::prefix('invoices')->group(function () {
    Route::get('/', [InvoiceController::class, 'index'])->middleware('permission:invoices.list');
    Route::get('{invoice}', [InvoiceController::class, 'show'])->middleware('permission:invoices.list');
    Route::get('{invoice}/lines', [InvoiceLineController::class, 'index'])
        ->middleware('permission:invoices.list');
    Route::get('{invoice}/lines/{line}', [InvoiceLineController::class, 'show'])
        ->middleware('permission:invoices.list');

    Route::post('{invoice}/pay', [InvoiceController::class, 'pay'])
        ->middleware('permission:invoices.pay');
});

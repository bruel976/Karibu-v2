<?php

namespace Database\Seeders;

use App\Models\Permission;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\DB;

/**
 * Charge la matrice rôles / autorisations de Karibu Dagoni.
 *
 * Source : docs/permissions-matrix-conception.json (conception à trois rôles,
 * les droits de l'ancien tenant_manager étant fusionnés dans tenant_admin).
 *
 * Le seeder est idempotent : il peut être relancé après modification de la
 * matrice, il met à jour les libellés, ajoute les nouvelles lignes et retire
 * les attributions qui ne sont plus dans la matrice.
 */
class PermissionMatrixSeeder extends Seeder
{
    /**
     * Portées possibles d'une autorisation pour un rôle.
     */
    public const SCOPE_FULL = 'full';

    public const SCOPE_OWN_ACCOUNT = 'own_account';

    public const SCOPE_PUBLIC = 'public';

    /**
     * @var list<array{id: string, label: string, scope: string, niveau: int}>
     */
    public const ROLES = [
        [
            'id' => 'super_admin',
            'label' => 'Super administrateur',
            'scope' => 'Plateforme entière, tous les tenants',
            'level' => 1,
        ],
        [
            'id' => 'tenant_admin',
            'label' => 'Administrateur du tenant',
            'scope' => 'Son tenant uniquement, accès complet',
            'level' => 2,
        ],
        [
            'id' => 'employee',
            'label' => 'Employé terrain',
            'scope' => 'Son propre compte et ses propres pointages',
            'level' => 3,
        ],
    ];

    /**
     * Une entrée par ligne de la matrice. La clé roles porte la valeur de la
     * case : absente = refusé, sinon la portée accordée à ce rôle.
     *
     * @var list<array{id: string, module: string, resource: string, roles: array<string, string>, notes?: string}>
     */
    public const PERMISSIONS = [
        [
            'id' => 'auth.account',
            'module' => 'Auth',
            'resource' => 'Connexion / onboarding / profil',
            'roles' => [
                'super_admin' => self::SCOPE_OWN_ACCOUNT,
                'tenant_admin' => self::SCOPE_OWN_ACCOUNT,
                'employee' => self::SCOPE_OWN_ACCOUNT,
            ],
            'notes' => 'Routes publiques pour OTP/password ; routes /auth/me, /change-password, /profile authentifiées pour tout utilisateur.',
        ],
        [
            'id' => 'admin.dashboard',
            'module' => 'Admin',
            'resource' => 'Dashboard plateforme',
            'roles' => ['super_admin' => self::SCOPE_FULL],
            'notes' => 'GET /admin/*',
        ],
        [
            'id' => 'tenants.manage',
            'module' => 'Tenants',
            'resource' => 'CRUD tenants',
            'roles' => ['super_admin' => self::SCOPE_FULL],
            'notes' => 'Création, modification, suppression des tenants.',
        ],
        [
            'id' => 'tenants.view',
            'module' => 'Tenants',
            'resource' => 'Voir les tenants (admin)',
            'roles' => ['super_admin' => self::SCOPE_FULL],
        ],
        [
            'id' => 'tenant.dashboard',
            'module' => 'Tenant (backoffice)',
            'resource' => 'Dashboard du tenant',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'GET /tenant/dashboard',
        ],
        [
            'id' => 'tenant.settings.view',
            'module' => 'Tenant (backoffice)',
            'resource' => 'Paramètres du tenant (lecture)',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'GET /tenant/settings',
        ],
        [
            'id' => 'tenant.settings.update',
            'module' => 'Tenant (backoffice)',
            'resource' => 'Paramètres du tenant (modification)',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'PATCH /tenant/settings',
        ],
        [
            'id' => 'tenant.logo.view',
            'module' => 'Tenant (backoffice)',
            'resource' => 'Logo du tenant (lecture)',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'GET /tenant/logo',
        ],
        [
            'id' => 'tenant.logo.manage',
            'module' => 'Tenant (backoffice)',
            'resource' => 'Logo du tenant (écriture/suppression)',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'PUT/DELETE /tenant/logo',
        ],
        [
            'id' => 'tenant.options.manage',
            'module' => 'Tenant (backoffice)',
            'resource' => 'Options du tenant',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'GET/PATCH /tenant/options',
        ],
        [
            'id' => 'tenant.subscription.view',
            'module' => 'Tenant (backoffice)',
            'resource' => 'Abonnement du tenant (lecture)',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'GET /tenant/subscription',
        ],
        [
            'id' => 'tenant.api-key.manage',
            'module' => 'API publique',
            'resource' => 'Clé API du tenant (statut, générer, révoquer)',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'GET/POST/DELETE /tenant/api-key',
        ],
        [
            'id' => 'api.v1.access',
            'module' => 'API publique',
            'resource' => 'Endpoints /v1',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => "Clé d'API ou JWT. Nécessite l'option api_access.",
        ],
        [
            'id' => 'employees.list',
            'module' => 'Employés',
            'resource' => 'Lister les employés du tenant',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'GET /tenant/employees',
        ],
        [
            'id' => 'employees.create',
            'module' => 'Employés',
            'resource' => 'Créer un employé',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'POST /tenant/employees',
        ],
        [
            'id' => 'employees.update',
            'module' => 'Employés',
            'resource' => 'Modifier un employé',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'PATCH /tenant/employees/:id',
        ],
        [
            'id' => 'employees.delete',
            'module' => 'Employés',
            'resource' => 'Supprimer un employé',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'DELETE /tenant/employees/:id et /hard',
        ],
        [
            'id' => 'team.manage',
            'module' => 'Équipe',
            'resource' => "Gestion de l'équipe (users tenant)",
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'CRUD /tenant/team.',
        ],
        [
            'id' => 'beneficiaries.list',
            'module' => 'Bénéficiaires',
            'resource' => 'Lister les bénéficiaires',
            'roles' => [
                'super_admin' => self::SCOPE_FULL,
                'tenant_admin' => self::SCOPE_FULL,
                'employee' => self::SCOPE_FULL,
            ],
            'notes' => 'GET /tenant/beneficiaries',
        ],
        [
            'id' => 'beneficiaries.manage',
            'module' => 'Bénéficiaires',
            'resource' => 'Créer / modifier / supprimer un bénéficiaire',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'POST/PATCH/DELETE /tenant/beneficiaries',
        ],
        [
            'id' => 'beneficiaries.signature',
            'module' => 'Bénéficiaires',
            'resource' => 'Signature de référence du bénéficiaire',
            'roles' => [
                'super_admin' => self::SCOPE_FULL,
                'tenant_admin' => self::SCOPE_FULL,
                'employee' => self::SCOPE_FULL,
            ],
            'notes' => 'PUT /tenant/beneficiaries/:id/signature',
        ],
        [
            'id' => 'pointages.list',
            'module' => 'Pointages',
            'resource' => 'Lister tous les pointages',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'GET /pointages',
        ],
        [
            'id' => 'pointages.view-own',
            'module' => 'Pointages',
            'resource' => 'Voir ses pointages du mois',
            'roles' => [
                'super_admin' => self::SCOPE_FULL,
                'tenant_admin' => self::SCOPE_FULL,
                'employee' => self::SCOPE_OWN_ACCOUNT,
            ],
            'notes' => 'GET /pointages/moi',
        ],
        [
            'id' => 'pointages.record',
            'module' => 'Pointages',
            'resource' => 'Pointer une arrivée / un départ',
            'roles' => [
                'super_admin' => self::SCOPE_FULL,
                'tenant_admin' => self::SCOPE_FULL,
                'employee' => self::SCOPE_OWN_ACCOUNT,
            ],
            'notes' => 'POST /pointages/arrivee et /depart. Un employé ne peut pointer que pour lui-même.',
        ],
        [
            'id' => 'reports.generate',
            'module' => 'Rapports',
            'resource' => 'Générer des rapports',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'GET /reports/*',
        ],
        [
            'id' => 'payroll.items.manage',
            'module' => 'Paie',
            'resource' => 'Catalogue de rubriques canoniques',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'GET/POST/PATCH/DELETE /tenant/payroll/items',
        ],
        [
            'id' => 'payroll.mappings.manage',
            'module' => 'Paie',
            'resource' => 'Mappings rubriques',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'GET/POST/PATCH/DELETE /tenant/payroll/mappings',
        ],
        [
            'id' => 'payroll.allocation.view',
            'module' => 'Paie',
            'resource' => 'Ventilation (prévisualisation)',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'GET /tenant/payroll/ventilation',
        ],
        [
            'id' => 'payroll.lines.generate',
            'module' => 'Paie',
            'resource' => 'Générer les lignes de paie',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'POST /tenant/payroll/lines',
        ],
        [
            'id' => 'payroll.lines.list',
            'module' => 'Paie',
            'resource' => 'Lister les lignes de paie',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'GET /tenant/payroll/lines',
        ],
        [
            'id' => 'payroll.profiles.manage',
            'module' => 'Paie',
            'resource' => "Profils d'export",
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'GET/POST/PATCH/DELETE /tenant/payroll/profiles',
        ],
        [
            'id' => 'payroll.exports.run',
            'module' => 'Paie',
            'resource' => 'Exports de paie',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'POST /tenant/payroll/exports',
        ],
        [
            'id' => 'payroll.periods.manage',
            'module' => 'Paie',
            'resource' => 'Statuts des périodes',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'GET/PUT /tenant/payroll/periodes',
        ],
        [
            'id' => 'admin.invoices.list',
            'module' => 'Factures',
            'resource' => 'Lister toutes les factures (super admin)',
            'roles' => ['super_admin' => self::SCOPE_FULL],
            'notes' => 'GET /admin/invoices',
        ],
        [
            'id' => 'invoices.list',
            'module' => 'Factures',
            'resource' => 'Factures du tenant',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'GET /invoices',
        ],
        [
            'id' => 'invoices.pay',
            'module' => 'Factures',
            'resource' => 'Payer une facture',
            'roles' => ['super_admin' => self::SCOPE_FULL, 'tenant_admin' => self::SCOPE_FULL],
            'notes' => 'POST /factures/pay',
        ],
        [
            'id' => 'admin.subscriptions.manage',
            'module' => 'Abonnements',
            'resource' => 'Gestion des abonnements',
            'roles' => ['super_admin' => self::SCOPE_FULL],
            'notes' => 'GET /admin/subscriptions',
        ],
        [
            'id' => 'plans.public.view',
            'module' => 'Forfaits',
            'resource' => 'Grille tarifaire publique',
            'roles' => [
                'super_admin' => self::SCOPE_PUBLIC,
                'tenant_admin' => self::SCOPE_PUBLIC,
                'employee' => self::SCOPE_PUBLIC,
            ],
            'notes' => 'GET /plans/public — accessible sans auth.',
        ],
        [
            'id' => 'plans.list',
            'module' => 'Forfaits',
            'resource' => 'Lister les forfaits',
            'roles' => [
                'super_admin' => self::SCOPE_FULL,
                'tenant_admin' => self::SCOPE_FULL,
                'employee' => self::SCOPE_FULL,
            ],
            'notes' => 'GET /plans. Les non-super-admin ne voient que les forfaits actifs.',
        ],
        [
            'id' => 'plans.manage',
            'module' => 'Forfaits',
            'resource' => 'Créer / modifier / supprimer les forfaits',
            'roles' => ['super_admin' => self::SCOPE_FULL],
            'notes' => 'POST/PATCH/DELETE /plans',
        ],
        [
            'id' => 'platform-options.manage',
            'module' => 'Options de plateforme',
            'resource' => 'Gérer les options de plateforme',
            'roles' => ['super_admin' => self::SCOPE_FULL],
            'notes' => 'CRUD /platform-options',
        ],
        [
            'id' => 'admin.audit.view',
            'module' => 'Audit',
            'resource' => "Journal d'audit",
            'roles' => ['super_admin' => self::SCOPE_FULL],
            'notes' => 'GET /admin/audit',
        ],
        [
            'id' => 'admin.gdpr.user-data',
            'module' => 'RGPD',
            'resource' => "Export / suppression des données d'un utilisateur",
            'roles' => ['super_admin' => self::SCOPE_FULL],
            'notes' => 'GET/DELETE /admin/gdpr/users/:userId/*',
        ],
        [
            'id' => 'admin.gdpr.requests.list',
            'module' => 'RGPD',
            'resource' => 'Lister les demandes RGPD',
            'roles' => ['super_admin' => self::SCOPE_FULL],
            'notes' => 'GET /admin/gdpr/requests',
        ],
        [
            'id' => 'gdpr.revoke-consent',
            'module' => 'RGPD',
            'resource' => 'Révoquer son consentement',
            'roles' => [
                'super_admin' => self::SCOPE_OWN_ACCOUNT,
                'tenant_admin' => self::SCOPE_OWN_ACCOUNT,
                'employee' => self::SCOPE_OWN_ACCOUNT,
            ],
            'notes' => 'POST /gdpr/revoke-consent — tout utilisateur authentifié.',
        ],
        [
            'id' => 'admin.settings.manage',
            'module' => 'Paramètres plateforme',
            'resource' => 'Configuration SMTP, OTP, etc.',
            'roles' => ['super_admin' => self::SCOPE_FULL],
            'notes' => 'GET/PUT /admin/settings. Lecture publique partielle via /admin/settings/public.',
        ],
        [
            // La matrice ne nomme pas cette lecture séparément : sa note sur
            // admin.settings.manage mentionne « lecture publique partielle via
            // /admin/settings/public ». Comme chaque route porte ici une
            // autorisation, cette lecture a la sienne, marquée publique.
            'id' => 'admin.settings.public.view',
            'module' => 'Paramètres plateforme',
            'resource' => 'Sous-ensemble public des réglages',
            'roles' => [
                'super_admin' => self::SCOPE_PUBLIC,
                'tenant_admin' => self::SCOPE_PUBLIC,
                'employee' => self::SCOPE_PUBLIC,
            ],
            'notes' => 'GET /admin/settings/public — accessible sans auth (mode OTP, coordonnées).',
        ],
        [
            'id' => 'tenant.webhooks.manage',
            'module' => 'Webhooks',
            'resource' => 'Configurer les webhooks du tenant',
            // La matrice réserve ce droit au tenant_admin : le super_admin ne
            // configure pas les webhooks d'un tenant.
            'roles' => ['tenant_admin' => self::SCOPE_FULL],
            'notes' => 'CRUD /tenant/webhooks',
        ],
        [
            'id' => 'checkout.fake.use',
            'module' => 'Checkout',
            'resource' => 'Simulation de paiement',
            'roles' => [
                'super_admin' => self::SCOPE_PUBLIC,
                'tenant_admin' => self::SCOPE_PUBLIC,
                'employee' => self::SCOPE_PUBLIC,
            ],
            'notes' => 'GET/POST /checkout/fake/* — utilisé par la page de paiement fake.',
        ],
        [
            'id' => 'health.view',
            'module' => 'Santé',
            'resource' => 'Health check',
            'roles' => [
                'super_admin' => self::SCOPE_PUBLIC,
                'tenant_admin' => self::SCOPE_PUBLIC,
                'employee' => self::SCOPE_PUBLIC,
            ],
            'notes' => 'GET /health',
        ],
        [
            'id' => 'api-docs.view',
            'module' => 'Documentation',
            'resource' => 'Swagger UI',
            'roles' => [
                'super_admin' => self::SCOPE_PUBLIC,
                'tenant_admin' => self::SCOPE_PUBLIC,
                'employee' => self::SCOPE_PUBLIC,
            ],
            'notes' => 'GET /api-docs',
        ],
    ];

    public function run(): void
    {
        $this->loadRoles();
        $this->loadPermissions();
        $this->loadAssignments();

        Permission::flushCache();
    }

    private function loadRoles(): void
    {
        DB::table('roles')->upsert(
            collect(self::ROLES)->map(fn (array $role) => $role + ['created_at' => now()])->all(),
            ['id'],
            ['label', 'scope', 'level'],
        );
    }

    private function loadPermissions(): void
    {
        DB::table('permissions')->upsert(
            collect(self::PERMISSIONS)->map(fn (array $permission) => [
                'id' => $permission['id'],
                'module' => $permission['module'],
                'resource' => $permission['resource'],
                'is_public' => in_array(self::SCOPE_PUBLIC, $permission['roles'], true),
                'notes' => $permission['notes'] ?? null,
                'created_at' => now(),
            ])->all(),
            ['id'],
            ['module', 'resource', 'is_public', 'notes'],
        );
    }

    private function loadAssignments(): void
    {
        $assignments = collect(self::PERMISSIONS)
            ->flatMap(fn (array $permission) => collect($permission['roles'])
                ->map(fn (string $portee, string $roleId) => [
                    'role_id' => $roleId,
                    'permission_id' => $permission['id'],
                    'scope' => $portee,
                ])
                ->values())
            ->all();

        DB::table('permission_role')->upsert($assignments, ['role_id', 'permission_id'], ['scope']);

        // Retire les attributions qui ne figurent plus dans la matrice.
        $pairs = collect($assignments)->map(fn (array $line) => $line['role_id'].'|'.$line['permission_id'])->all();

        DB::table('permission_role')
            ->whereNotIn(DB::raw("CONCAT(role_id, '|', permission_id)"), $pairs)
            ->delete();

        // Retire les permissions et rôles supprimés de la matrice.
        DB::table('permissions')->whereNotIn('id', collect(self::PERMISSIONS)->pluck('id'))->delete();
        DB::table('roles')->whereNotIn('id', collect(self::ROLES)->pluck('id'))->delete();
    }
}

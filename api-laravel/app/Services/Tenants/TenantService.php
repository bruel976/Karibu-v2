<?php

namespace App\Services\Tenants;

use App\Exceptions\Domain\Conflict;
use App\Exceptions\Domain\NotFound;
use App\Exceptions\Domain\RuleViolation;
use App\Models\Beneficiary;
use App\Models\ExportProfile;
use App\Models\Plan;
use App\Models\PointageAnomaly;
use App\Models\PointageSession;
use App\Models\Role;
use App\Models\Subscription;
use App\Models\Tenant;
use App\Models\User;
use App\Services\Auth\AuditLogger;
use App\Services\Auth\TokenService;
use App\Services\Pointages\PointageService;
use App\Services\Support\ResourceService;
use App\Services\Webhooks\WebhookDispatcher;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Support\Arr;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

/**
 * Clients SaaS de la plateforme.
 *
 * Le tenant n'a pas de colonne tenant_id : son cloisonnement porte sur sa propre
 * clé, un tenant_admin ne voyant que le sien.
 */
class TenantService extends ResourceService
{
    protected bool $tenantScoped = false;

    /**
     * Identifiants du référent accompagnant la création du tenant : retirés du
     * jeu de données avant l'insertion, ils servent ensuite à provisionner son
     * compte dans la même transaction.
     *
     * @var list<string>
     */
    private const REFERENT_FIELDS = [
        'referent_first_name',
        'referent_last_name',
        'referent_email',
        'referent_phone',
    ];

    protected array $sortable = ['name', 'code', 'created_at', 'expires_on', 'mrr'];

    protected string $defaultSort = 'created_at';

    protected array $listRelations = ['plan'];

    protected array $detailRelations = ['plan', 'contactUser'];

    protected string $duplicateMessage = 'Un tenant utilise déjà ce code.';

    public function __construct(
        private readonly TokenService $tokens,
        private readonly AuditLogger $audit,
        private readonly WebhookDispatcher $webhooks,
        private readonly TenantAnonymizer $anonymizer,
    ) {}

    protected function model(): string
    {
        return Tenant::class;
    }

    /**
     * Émet un jeton d'usurpation pour aller constater un problème chez un client.
     *
     * L'usurpation prend l'identité d'un compte réel du tenant — son contact s'il
     * est administrateur actif, sinon le plus ancien administrateur actif —
     * plutôt qu'un sujet synthétique : le garde reste inchangé, et le journal
     * d'audit désigne un compte qui existe.
     *
     * @return array<string, mixed>
     */
    public function impersonate(Context $context, string $tenantId): array
    {
        $tenant = Tenant::query()->findOrFail($tenantId);
        $target = $this->impersonationTarget($tenant);

        $tokens = $this->tokens->issueImpersonation($target, $context->actor);

        $this->audit->record(
            'auth.impersonate',
            $context->actor,
            null,
            'tenant',
            (string) $tenant->getKey(),
        );

        return [
            'tenant' => ['id' => $tenant->getKey(), 'name' => $tenant->name, 'code' => $tenant->code],
            'user' => ['id' => $target->getKey(), 'role' => $target->role, 'full_name' => $target->full_name],
            'tokens' => $tokens,
        ];
    }

    private function impersonationTarget(Tenant $tenant): User
    {
        $admins = fn () => User::query()
            ->where('tenant_id', $tenant->getKey())
            ->where('role', Role::TENANT_ADMIN)
            ->where('status', 'active');

        $target = ($tenant->contact_user_id === null ? null : $admins()->whereKey($tenant->contact_user_id)->first())
            ?? $admins()->orderBy('created_at')->first();

        if ($target === null) {
            throw new Conflict(
                'NO_IMPERSONATION_TARGET',
                "Ce tenant n'a aucun administrateur actif dont prendre l'identité.",
            );
        }

        return $target;
    }

    protected function query(Context $context): Builder
    {
        $query = Tenant::query();

        $tenant = $context->tenantForRead();

        if ($tenant !== null) {
            $query->whereKey($tenant);
        }

        return $query;
    }

    protected function applyFilters(Builder $query, Criteria $criteria, Context $context): void
    {
        // Effectif de chaque client, pour la liste de la plateforme.
        $query->withCount(['users as employees' => fn (Builder $users) => $users->where('role', Role::EMPLOYEE)]);

        if ($status = $criteria->text('status')) {
            $query->where('status', $status);
        }

        $this->applySearch($query, $criteria, ['name', 'code']);
    }

    /**
     * Paramètres du tenant de l'acteur, tels que son administrateur les voit.
     */
    public function settings(Context $context): Tenant
    {
        $tenant = $this->currentTenant($context)->load('plan');

        // Les options du forfait voyagent avec les paramètres : l'écran de
        // réglages doit savoir ce que le forfait autorise (géolocalisation,
        // SMS…) sans pouvoir appeler l'endpoint de gestion des forfaits,
        // réservé à la plateforme. Un tenant, une requête.
        if ($tenant->plan !== null) {
            $tenant->plan->setAttribute('options', $tenant->plan->optionSlugs());
        }

        return $tenant;
    }

    /**
     * Modification par un tenant de ses propres paramètres.
     *
     * Le forfait, le statut, la date d'expiration et le MRR relèvent de la
     * plateforme : ils ne passent pas par ici, seulement par le CRUD tenants.
     *
     * @param  array<string, mixed>  $data
     */
    public function updateSettings(Context $context, array $data): Tenant
    {
        $tenant = $this->currentTenant($context);

        $this->requireSameTenantReferences($data, (string) $tenant->getKey());

        $tenant->update($data);

        return $tenant->refresh();
    }

    protected function beforeCreate(Context $context, array $data): array
    {
        $this->rejectPrematureReferences($data);

        return $data;
    }

    /**
     * Création d'un client, avec provisionnement optionnel du compte de son
     * référent. Le bloc référent est un tout : si l'un des quatre champs est
     * présent, la validation en a exigé les autres, et le compte est créé
     * ici, sans mot de passe — la première connexion se fait par code à usage
     * unique, et le référent définit lui-même son mot de passe ensuite
     * (change-password n'exige pas l'actuel tant qu'il est nul).
     *
     * Tout se passe dans une transaction : un échec du provisionnement ne
     * laisse pas de tenant orphelin.
     *
     * @param  array<string, mixed>  $data
     */
    public function create(Context $context, array $data): Model
    {
        $referent = Arr::only($data, self::REFERENT_FIELDS);
        $data = Arr::except($data, self::REFERENT_FIELDS);
        $referent = $referent === [] ? null : $referent;

        return DB::transaction(function () use ($context, $data, $referent): Model {
            /** @var Tenant $tenant */
            $tenant = parent::create($context, $data);

            if ($referent !== null) {
                $this->provisionReferent($tenant, $referent);
            }

            $this->openSubscription($tenant);

            return $tenant;
        });
    }

    /**
     * Un tenant créé actif, avec son forfait et son échéance, est un client qui
     * paie : son abonnement s'ouvre avec lui, sans quoi il resterait invisible
     * du MRR et ne pourrait être ni renouvelé ni suspendu. Un essai ou un
     * tenant suspendu à la création n'engage encore aucun revenu.
     */
    private function openSubscription(Tenant $tenant): void
    {
        if ($tenant->status !== 'active' || $tenant->plan_id === null) {
            return;
        }

        Subscription::query()->withoutGlobalScope('tenant')->create([
            'tenant_id' => $tenant->getKey(),
            'plan_id' => $tenant->plan_id,
            'starts_on' => now()->toDateString(),
            'ends_on' => $tenant->expires_on,
            'status' => 'active',
        ]);

        $prix = Plan::query()->whereKey($tenant->plan_id)->value('monthly_price');
        $tenant->update(['mrr' => $prix === null ? 0 : (float) $prix]);
    }

    /**
     * @param  array<string, mixed>  $referent
     */
    private function provisionReferent(Tenant $tenant, array $referent): void
    {
        $user = User::create([
            'tenant_id' => $tenant->getKey(),
            'role' => Role::TENANT_ADMIN,
            'status' => 'active',
            'first_name' => (string) $referent['referent_first_name'],
            'last_name' => (string) $referent['referent_last_name'],
            'email' => $referent['referent_email'] ?? null,
            'phone' => $referent['referent_phone'] ?? null,
        ]);

        $tenant->update(['contact_user_id' => $user->getKey()]);
    }

    /**
     * Mise à jour d'un client, avec répercussion optionnelle sur le compte de
     * son référent. Comme en création, le bloc référent est un tout : présent,
     * il met à jour le contact existant (ou le provisionne si le tenant n'en a
     * pas encore), absent, il ne touche à rien. Sans ce traitement, la mise à
     * jour classique ignorerait silencieusement les champs referent_*.
     *
     * @param  array<string, mixed>  $data
     */
    public function update(Context $context, string $id, array $data): Model
    {
        $referent = Arr::only($data, self::REFERENT_FIELDS);
        $data = Arr::except($data, self::REFERENT_FIELDS);

        return DB::transaction(function () use ($context, $id, $data, $referent): Model {
            /** @var Tenant $tenant */
            $tenant = parent::update($context, $id, $data);

            if ($referent !== []) {
                if ($tenant->contact_user_id !== null) {
                    $this->updateReferent($tenant, $referent);
                } else {
                    $this->provisionReferent($tenant, $referent);
                }
            }

            return $tenant->load($this->detailRelations);
        });
    }

    /**
     * @param  array<string, string>  $referent
     */
    private function updateReferent(Tenant $tenant, array $referent): void
    {
        User::whereKey($tenant->contact_user_id)->update(array_filter([
            'first_name' => $referent['referent_first_name'] ?? null,
            'last_name' => $referent['referent_last_name'] ?? null,
            'email' => $referent['referent_email'] ?? null,
            'phone' => $referent['referent_phone'] ?? null,
        ], static fn ($value) => $value !== null));
    }

    /**
     * Rétablissement d'un client sorti du portefeuille : le soft-delete est
     * annulé, la fiche et toutes ses données reprennent exactement comme elles
     * étaient — c'est le pendant du DELETE, pas une création.
     */
    public function restore(Context $context, string $id): Tenant
    {
        $tenant = $this->resolveWithTrashed($context, $id);

        if (! $tenant->trashed()) {
            throw new NotFound('RESOURCE_NOT_FOUND', 'Cette ressource est introuvable.');
        }

        $tenant->restore();

        $this->audit->record(
            'tenant.restored',
            $context->actor,
            null,
            'tenants',
            (string) $tenant->getKey(),
        );

        $this->webhooks->dispatch('tenant.restored', (string) $tenant->getKey(), [
            'code' => $tenant->code,
            'name' => $tenant->name,
        ]);

        return $tenant;
    }

    /**
     * Purge RGPD d'un client : anonymisation des comptes, des bénéficiaires
     * et des noms recopiés dans les pointages. Factures, pointages et lignes
     * de paie restent en place — ce sont des pièces comptables — mais ne
     * portent plus aucune identité. Le tenant peut être actif ou supprimé
     * (soft-delete) : la purge clôt définitivement la relation.
     */
    public function anonymize(Context $context, string $id): Tenant
    {
        $tenant = $this->resolveWithTrashed($context, $id);

        $this->anonymizer->anonymize($tenant);

        $this->audit->record(
            'tenant.anonymize',
            $context->actor,
            null,
            'tenants',
            (string) $tenant->getKey(),
        );

        return $tenant->load($this->detailRelations);
    }

    /**
     * Résolution y compris des tenants soft-deleted : la purge RGPD s'applique
     * précisément à des clients déjà sortis du portefeuille. Le cloisonnement
     * habituel s'applique — un tenant_admin ne purge que le sien.
     */
    private function resolveWithTrashed(Context $context, string $id): Tenant
    {
        $query = Tenant::withTrashed();

        $tenant = $context->tenantForRead();

        if ($tenant !== null) {
            $query->whereKey($tenant);
        }

        $model = $query->find($id);

        if ($model === null) {
            throw new NotFound('RESOURCE_NOT_FOUND', 'Cette ressource est introuvable.');
        }

        return $model;
    }

    protected function beforeUpdate(Context $context, Model $model, array $data): array
    {
        $this->requireSameTenantReferences($data, (string) $model->getKey());

        return $data;
    }

    /**
     * Un tenant qui vient d'être créé n'a évidemment pas encore d'abonnement
     * webhook : l'évènement ne part donc que vers ceux d'un tenant existant, ce
     * qui n'arrive qu'au super_admin créant un tenant pour un groupe déjà
     * client. Il est émis quand même pour que la liste des évènements
     * souscriptibles ne promette rien qu'elle ne tienne.
     */
    protected function afterCreate(Context $context, Model $model): void
    {
        $this->webhooks->dispatch('tenant.created', (string) $model->getKey(), [
            'code' => $model->code,
            'name' => $model->name,
            'plan_id' => $model->plan_id,
        ]);
    }

    /**
     * @param  array<string, mixed>  $previous
     */
    protected function afterUpdate(Context $context, Model $model, array $previous): void
    {
        $this->webhooks->dispatch('tenant.updated', (string) $model->getKey(), [
            'code' => $model->code,
            'name' => $model->name,
            'plan_id' => $model->plan_id,
            'status' => $model->status,
        ]);

        // La résiliation est annoncée à part, et seulement au franchissement :
        // c'est l'évènement qui fait arrêter les traitements chez le client, il
        // ne doit pas se répéter à chaque enregistrement d'un tenant résilié.
        if ($model->status === 'cancelled' && ($previous['status'] ?? null) !== 'cancelled') {
            $this->webhooks->dispatch('tenant.cancelled', (string) $model->getKey(), [
                'code' => $model->code,
                'name' => $model->name,
            ]);
        }
    }

    /**
     * Tenant de l'acteur ; un super_admin désigne le sien avec tenant_id.
     */
    /**
     * Logo du tenant, tel qu'il est stocké : data URL base64 ou URL de stockage.
     */
    public function logo(Context $context): ?string
    {
        return $this->currentTenant($context)->logo;
    }

    public function updateLogo(Context $context, string $logo): Tenant
    {
        $tenant = $this->currentTenant($context);

        $tenant->update(['logo' => $logo]);

        return $tenant->refresh();
    }

    public function removeLogo(Context $context): void
    {
        $this->currentTenant($context)->update(['logo' => null]);
    }

    /**
     * État de la clé d'API : son existence et sa date, jamais sa valeur — seul
     * son hash est conservé.
     *
     * @return array{configured: bool, created_at: string|null}
     */
    public function apiKeyStatus(Context $context): array
    {
        $tenant = $this->currentTenant($context);

        return [
            'configured' => $tenant->api_key_hash !== null,
            'created_at' => $tenant->api_key_created_at?->toIso8601String(),
        ];
    }

    /**
     * Génère une clé et la renvoie en clair : c'est la seule fois où elle est
     * visible. Générer à nouveau invalide la précédente.
     *
     * @return array{api_key: string, created_at: string|null}
     */
    public function generateApiKey(Context $context): array
    {
        $tenant = $this->currentTenant($context);

        $key = 'kd_'.Str::random(48);

        $tenant->forceFill([
            'api_key_hash' => hash('sha256', $key),
            'api_key_created_at' => now(),
        ])->save();

        return ['api_key' => $key, 'created_at' => $tenant->refresh()->api_key_created_at?->toIso8601String()];
    }

    public function revokeApiKey(Context $context): void
    {
        $this->currentTenant($context)->forceFill([
            'api_key_hash' => null,
            'api_key_created_at' => null,
        ])->save();
    }

    /**
     * Tableau de bord du tenant : ce que son administrateur voit en arrivant.
     *
     * Les compteurs sont volontairement explicites plutôt que déduits de
     * relations : le tenant est déjà résolu, et une agrégation par requête reste
     * lisible.
     *
     * @return array<string, mixed>
     */
    public function dashboard(Context $context): array
    {
        $tenant = $this->currentTenant($context);
        $tenantId = (string) $tenant->getKey();
        $now = now()->setTimezone(PointageService::TIMEZONE);
        $today = $now->toDateString();
        $month = $now->format('Y-m');

        $pointages = PointageSession::query()->withoutGlobalScope('tenant')->where('tenant_id', $tenantId);
        $monthPointages = (clone $pointages)->whereRaw("DATE_FORMAT(`date`, '%Y-%m') = ?", [$month]);
        $weekPointages = (clone $pointages)
            ->whereRaw("`date` >= ?", [$now->copy()->subDays(6)->toDateString()]);

        return [
            'tenant' => ['id' => $tenantId, 'name' => $tenant->name, 'status' => $tenant->status],
            'employees' => User::query()->where('tenant_id', $tenantId)->where('role', Role::EMPLOYEE)->count(),
            'team' => User::query()->where('tenant_id', $tenantId)->count(),
            'beneficiaries' => Beneficiary::query()->withoutGlobalScope('tenant')
                ->where('tenant_id', $tenantId)->count(),
            'pointages_today' => (clone $pointages)->whereDate('date', $today)->count(),
            'open_missions' => (clone $pointages)->open()->count(),
            'minutes_this_month' => (int) (clone $monthPointages)->sum('duration_minutes'),
            'expires_on' => $tenant->expires_on?->toDateString(),

            // Agrégats propres au tableau de bord, calculés côté API.
            'sessions' => [
                'total' => (clone $monthPointages)->count(),
                'completed' => (clone $monthPointages)->whereNotNull('departure_time')->count(),
            ],
            'anomalies' => (clone $monthPointages)
                ->whereHas('anomalies', fn ($query) => $query->where('status', PointageAnomaly::STATUS_OPEN))
                ->count(),
            'weekly_hours' => $this->weeklyHours($weekPointages, $now),
            'weekly_sessions' => $this->weeklySessions($weekPointages, $now),
            'status_distribution' => (clone $monthPointages)
                ->selectRaw('status, COUNT(*) as count')
                ->groupBy('status')
                ->pluck('count', 'status')
                ->all(),
            'recent_sessions' => (clone $pointages)->with('beneficiary')
                ->orderByDesc('date')->orderByDesc('arrival_timestamp')
                ->limit(5)
                ->get()
                ->map(fn (PointageSession $session) => [
                    'employee' => $session->employee_name,
                    'beneficiary' => $session->arrival_beneficiary_name
                        ?? $session->beneficiary?->full_name,
                    'time' => $session->arrival_time !== null
                        ? substr((string) $session->arrival_time, 0, 5)
                        : null,
                    'status' => $session->status,
                    'date' => $session->date->toDateString(),
                ])
                ->all(),
            'team_today' => (clone $pointages)->with('employee')
                ->whereDate('date', $today)
                ->get()
                ->map(fn (PointageSession $session) => [
                    'name' => $session->employee?->full_name ?? $session->employee_name,
                    'area' => $session->arrival_address ?? $session->location,
                    'state' => $session->departure_time === null
                        ? 'En intervention'
                        : 'Terminé',
                ])
                ->unique('name')
                ->take(5)
                ->values()
                ->all(),
        ];
    }

    /**
     * Volume d'heures pointées par jour sur les 7 derniers jours, étiqueté en
     * français court pour un affichage immédiat côté client.
     *
     * @param  \Illuminate\Database\Eloquent\Builder  $weekPointages
     * @return list<array{day: string, hours: float}>
     */
    private function weeklyHours($weekPointages, \Illuminate\Support\Carbon $now): array
    {
        $minutes = (clone $weekPointages)
            ->selectRaw('`date`, SUM(duration_minutes) as minutes')
            ->groupBy('date')
            ->pluck('minutes', 'date');

        return $this->lastSevenDays($now)->map(fn (\Illuminate\Support\Carbon $day) => [
            'day' => ucfirst($day->locale('fr')->translatedFormat('D')),
            'hours' => round(((int) ($minutes[$day->toDateString()] ?? 0)) / 60, 1),
        ])->all();
    }

    /**
     * Interventions par jour sur les 7 derniers jours : planifiées (sessions
     * ouvertes ce jour-là) et complétées (départ enregistré).
     *
     * @param  \Illuminate\Database\Eloquent\Builder  $weekPointages
     * @return list<array{day: string, completed: int, planned: int}>
     */
    private function weeklySessions($weekPointages, \Illuminate\Support\Carbon $now): array
    {
        $rows = (clone $weekPointages)
            ->selectRaw('`date`, COUNT(*) as planned, SUM(departure_time IS NOT NULL) as completed')
            ->groupBy('date')
            ->get()
            ->keyBy(fn ($row) => $row->date instanceof \Illuminate\Support\Carbon ? $row->date->toDateString() : (string) $row->date);

        return $this->lastSevenDays($now)->map(fn (\Illuminate\Support\Carbon $day) => [
            'day' => ucfirst($day->locale('fr')->translatedFormat('D')),
            'completed' => (int) ($rows[$day->toDateString()]->completed ?? 0),
            'planned' => (int) ($rows[$day->toDateString()]->planned ?? 0),
        ])->all();
    }

    /**
     * Les 7 derniers jours jusqu'à aujourd'hui, du plus ancien au plus récent.
     *
     * @return \Illuminate\Support\Collection<\Illuminate\Support\Carbon>
     */
    private function lastSevenDays(\Illuminate\Support\Carbon $now): \Illuminate\Support\Collection
    {
        return collect(range(6, 0))->map(fn (int $offset) => $now->copy()->subDays($offset)->startOfDay());
    }

    private function currentTenant(Context $context): Tenant
    {
        return Tenant::query()->findOrFail($context->tenantForWrite());
    }

    /**
     * Le contact et le profil d'export d'un tenant doivent lui appartenir : les
     * règles exists: ne portent que sur users et export_profils, sans
     * cloisonnement.
     *
     * @param  array<string, mixed>  $data
     */
    private function requireSameTenantReferences(array $data, string $tenantId): void
    {
        $this->requireSameTenant(
            User::class,
            $data['contact_user_id'] ?? null,
            $tenantId,
            'CONTACT_OUTSIDE_TENANT',
            'Le contact désigné doit être un utilisateur de ce tenant.',
        );

        $this->requireSameTenant(
            ExportProfile::class,
            $data['payroll_export_profile_id'] ?? null,
            $tenantId,
            'EXPORT_PROFILE_OUTSIDE_TENANT',
            "Le profil d'export désigné doit appartenir à ce tenant.",
        );
    }

    /**
     * À la création, le tenant n'a encore ni utilisateur ni profil d'export :
     * ces deux références ne pourraient désigner que les lignes d'un autre
     * tenant. C'est aussi pourquoi leurs clés étrangères sont posées après coup.
     *
     * @param  array<string, mixed>  $data
     */
    private function rejectPrematureReferences(array $data): void
    {
        foreach (['contact_user_id', 'payroll_export_profile_id'] as $field) {
            if (($data[$field] ?? null) !== null) {
                throw new RuleViolation(
                    'PREMATURE_REFERENCE',
                    "Le champ {$field} ne peut être renseigné qu'une fois le tenant créé.",
                    ['champ' => $field],
                );
            }
        }
    }
}

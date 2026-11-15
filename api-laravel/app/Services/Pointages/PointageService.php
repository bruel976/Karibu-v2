<?php

namespace App\Services\Pointages;

use App\Exceptions\Domain\AccessDenied;
use App\Exceptions\Domain\Conflict;
use App\Exceptions\Domain\RuleViolation;
use App\Models\Beneficiary;
use App\Models\PointageAnomaly;
use App\Models\PointageSession;
use App\Models\PayrollPeriod;
use App\Models\Tenant;
use App\Models\User;
use App\Services\Support\ResourceService;
use App\Services\Webhooks\WebhookDispatcher;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\QueryException;

/**
 * Pointages de terrain : le CRUD d'administration, et les deux gestes de
 * l'employé — pointer une arrivée, pointer un départ.
 *
 * Un employé n'a que la portée propre_compte sur ces autorisations : il ne peut
 * pointer et consulter que pour lui-même. duree_minutes est calculée par MySQL.
 */
class PointageService extends ResourceService
{
    /**
     * Les dates et heures civiles sont celles de Mayotte, les horodatages sont
     * en UTC.
     */
    public const TIMEZONE = 'Indian/Mayotte';

    protected array $sortable = ['date', 'arrival_timestamp', 'duration_minutes', 'status'];

    protected string $defaultSort = 'date';

    protected array $detailRelations = ['beneficiary', 'anomalies'];

    /**
     * La liste d'administration embarque les anomalies : c'est ce qui alimente
     * le badge de statut et le tiroir de supervision, sans requête par ligne.
     *
     * @var list<string>
     */
    protected array $listRelations = ['anomalies'];

    protected string $duplicateMessage = "Une mission est déjà en cours pour cet employé aujourd'hui.";

    public function __construct(
        private readonly WebhookDispatcher $webhooks,
        private readonly AnomalyDetector $detector,
    ) {}

    protected function model(): string
    {
        return PointageSession::class;
    }

    /**
     * Les signatures et photos en base64 sont réservées à la fiche détaillée.
     */
    public function paginate(Context $context, Criteria $criteria): LengthAwarePaginator
    {
        $this->listColumns = PointageSession::LIST_COLUMNS;

        return parent::paginate($context, $criteria);
    }

    /**
     * Les pointages de l'acteur, par défaut sur le mois courant à Mayotte.
     */
    public function mine(Context $context, Criteria $criteria, ?string $month = null): LengthAwarePaginator
    {
        $month ??= now()->setTimezone(self::TIMEZONE)->format('Y-m');

        $query = PointageSession::query()
            ->where('employee_id', $context->actor->getKey())
            ->whereRaw("DATE_FORMAT(`date`, '%Y-%m') = ?", [$month]);

        $this->applySort($query, $criteria);

        return $query->paginate(perPage: $criteria->perPage, columns: PointageSession::LIST_COLUMNS);
    }

    /**
     * Pointage seul, sans ses relations, pour les écritures et les imbrications.
     */
    public function pointage(Context $context, string $id): PointageSession
    {
        /** @var PointageSession $pointage */
        $pointage = $this->resolve($context, $id);

        return $pointage;
    }

    /**
     * Pointer une arrivée : la date, l'heure et l'horodatage sont ceux de
     * maintenant, l'appelant ne les choisit pas.
     *
     * @param  array<string, mixed>  $data
     */
    public function recordArrival(Context $context, array $data): PointageSession
    {
        $now = now();
        $local = $now->copy()->setTimezone(self::TIMEZONE);

        /** @var PointageSession $pointage */
        $pointage = $this->create($context, array_merge($data, [
            'date' => $local->toDateString(),
            'arrival_time' => $local->format('H:i:s'),
            'arrival_timestamp' => $now,
            'status' => 'in_progress',
        ]));

        $settings = $this->latenessSettings((string) $pointage->tenant_id, (string) $pointage->employee_id);

        $this->flag($pointage, $this->detector->onArrival(
            $this->latenessTime(
                $local->toDateString(),
                $data['arrival_captured_time'] ?? null,
                $data['arrival_captured_date'] ?? null,
                $pointage->arrival_time,
            ),
            $pointage->arrival_employee_signature,
            $pointage->arrival_gps_accuracy === null ? null : (float) $pointage->arrival_gps_accuracy,
            $settings,
            $pointage->arrival_lat === null ? null : (float) $pointage->arrival_lat,
            $pointage->arrival_lng === null ? null : (float) $pointage->arrival_lng,
        ));

        $overlap = $this->overlappingMission($pointage);

        if ($overlap !== null) {
            $this->flag($pointage, [$overlap]);
        }

        $this->webhooks->dispatch('pointage.arrival', (string) $pointage->tenant_id, [
            'pointage_id' => $pointage->getKey(),
            'employee_id' => $pointage->employee_id,
            'employee_name' => $pointage->employee_name,
            'date' => $local->toDateString(),
            'time' => $pointage->arrival_time,
            'location' => $pointage->location,
        ]);

        return $pointage;
    }

    /**
     * Pointer le départ d'une mission ouverte.
     *
     * @param  array<string, mixed>  $data
     */
    public function recordDeparture(Context $context, string $id, array $data): PointageSession
    {
        $pointage = $this->pointage($context, $id);

        $this->denyOthers($context, (string) $pointage->employee_id);

        if ($pointage->departure_time !== null) {
            throw new Conflict(
                'POINTAGE_ALREADY_CLOSED',
                'Le départ de cette mission a déjà été pointé.',
            );
        }

        $now = now();

        $pointage->update($data + [
            'departure_time' => $now->copy()->setTimezone(self::TIMEZONE)->format('H:i:s'),
            'departure_timestamp' => $now,
            'status' => 'completed',
        ]);

        $pointage->refresh();

        $this->flag($pointage, $this->detector->onDeparture(
            $pointage->duration_minutes === null ? null : (int) $pointage->duration_minutes,
            $pointage->departure_employee_signature,
            $pointage->departure_gps_accuracy === null ? null : (float) $pointage->departure_gps_accuracy,
            $this->tenantSettings((string) $pointage->tenant_id),
        ));

        $this->webhooks->dispatch('pointage.departure', (string) $pointage->tenant_id, [
            'pointage_id' => $pointage->getKey(),
            'employee_id' => $pointage->employee_id,
            'employee_name' => $pointage->employee_name,
            'date' => $pointage->date->toDateString(),
            'time' => $pointage->departure_time,
            'duration_minutes' => $pointage->duration_minutes,
        ]);

        return $pointage;
    }

    /**
     * Pointer le départ sans connaître l'identifiant du pointage.
     *
     * Sur le terrain, l'employé dit « je repars » : c'est au serveur de
     * retrouver sa mission ouverte, pas au client de la mémoriser.
     *
     * @param  array<string, mixed>  $data
     */
    public function recordDepartureForActor(Context $context, ?string $pointageId, array $data): PointageSession
    {
        if ($pointageId !== null && $pointageId !== '') {
            return $this->recordDeparture($context, $pointageId, $data);
        }

        $open = $this->query($context)
            ->where('employee_id', $context->actor->getKey())
            ->open()
            ->orderByDesc('arrival_timestamp')
            ->first();

        if ($open === null) {
            throw new Conflict('NO_OPEN_POINTAGE', 'Aucune mission ouverte à clôturer.');
        }

        return $this->recordDeparture($context, (string) $open->getKey(), $data);
    }

    /**
     * Enregistre les anomalies détectées et bascule le statut.
     *
     * Le statut porte la conclusion — « anomalie » plutôt que « en cours » ou
     * « terminé » — parce que c'est sur lui que le backoffice filtre. Le détail
     * vit dans pointage_anomalies, une ligne par constat.
     *
     * @param  list<array{type: string, message: string}>  $anomalies
     */
    private function flag(PointageSession $pointage, array $anomalies): void
    {
        if ($anomalies === []) {
            return;
        }

        foreach ($anomalies as $anomaly) {
            // Une anomalie déjà constatée sur ce pointage n'est pas dupliquée :
            // le balayage quotidien est rejouable, et le journal doit rester
            // lisible.
            try {
                PointageAnomaly::query()->firstOrCreate(
                    [
                        'pointage_session_id' => $pointage->getKey(),
                        'type' => $anomaly['type'],
                    ],
                    ['message' => $anomaly['message'], 'source' => PointageAnomaly::SOURCE_AUTO],
                );
            } catch (QueryException $exception) {
                // L'index unique (pointage, type) tranche une course entre deux
                // requêtes concurrentes : la ligne vient d'être posée ailleurs,
                // elle n'est pas perdue.
                if ($this->mysqlErrorCode($exception) !== 1062) {
                    throw $exception;
                }
            }
        }

        $this->recomputeStatus($pointage);
    }

    /**
     * Colonnes dont une modification par la correction d'administration doit
     * rejouer la détection d'anomalies.
     *
     * @var list<string>
     */
    private const DETECTION_COLUMNS = [
        'arrival_time',
        'arrival_employee_signature',
        'arrival_gps_accuracy',
        'departure_time',
        'departure_timestamp',
        'departure_employee_signature',
        'departure_gps_accuracy',
    ];

    /**
     * Une correction d'horaires, de signature ou de géolocalisation rejoue la
     * détection : les anomalies automatiques devenues inapplicables sont levées,
     * celles qui persistent après avoir été résolues sont rouvertes. Les ajouts
     * manuels et les justifications humaines ne sont jamais touchés.
     *
     * @param  array<string, mixed>  $previous
     */
    protected function afterUpdate(Context $context, Model $model, array $previous): void
    {
        /** @var PointageSession $model */
        if (! $this->touchesDetection($model, $previous)) {
            return;
        }

        $this->reconcileAnomalies($model);
    }

    /**
     * @param  array<string, mixed>  $previous
     */
    private function touchesDetection(PointageSession $pointage, array $previous): bool
    {
        foreach (self::DETECTION_COLUMNS as $column) {
            $current = $pointage->getAttribute($column);
            $before = $previous[$column] ?? null;

            if ($current === null && $before === null) {
                continue;
            }

            if ((string) $current !== (string) $before) {
                return true;
            }
        }

        return false;
    }

    /**
     * Rejoue la détection sur un pointage corrigé et réconcilie le journal.
     */
    private function reconcileAnomalies(PointageSession $pointage): void
    {
        $settings = $this->latenessSettings((string) $pointage->tenant_id, (string) $pointage->employee_id);

        $detected = $this->detector->onArrival(
            $this->latenessTime(
                $pointage->date->toDateString(),
                $pointage->arrival_captured_time,
                $pointage->arrival_captured_date?->toDateString(),
                (string) $pointage->arrival_time,
            ),
            $pointage->arrival_employee_signature,
            $pointage->arrival_gps_accuracy === null ? null : (float) $pointage->arrival_gps_accuracy,
            $settings,
            $pointage->arrival_lat === null ? null : (float) $pointage->arrival_lat,
            $pointage->arrival_lng === null ? null : (float) $pointage->arrival_lng,
        );

        if ($pointage->departure_time !== null) {
            $detected = array_merge($detected, $this->detector->onDeparture(
                $pointage->duration_minutes === null ? null : (int) $pointage->duration_minutes,
                $pointage->departure_employee_signature,
                $pointage->departure_gps_accuracy === null ? null : (float) $pointage->departure_gps_accuracy,
                $settings,
                $pointage->departure_lat === null ? null : (float) $pointage->departure_lat,
                $pointage->departure_lng === null ? null : (float) $pointage->departure_lng,
            ));
        }

        // Constats qui ne relèvent pas du détecteur pur mais de la situation du
        // pointage parmi les autres : même liste, pour que la levée automatique
        // et la re-détection s'appliquent avec les mêmes règles.
        $overlap = $this->overlappingMission($pointage);

        if ($overlap !== null) {
            $detected[] = $overlap;
        }

        if ($this->periodIsClosed($pointage)) {
            $detected[] = [
                'type' => AnomalyDetector::CLOSED_PERIOD_MODIFICATION,
                'message' => "Pointage d'une période de paie clôturée ({$pointage->date->format('Y-m')}) modifié après coup.",
            ];
        }

        $detectedTypes = array_column($detected, 'type');

        foreach ($detected as $anomaly) {
            $existing = $pointage->anomalies()->where('type', $anomaly['type'])->first();

            if ($existing === null) {
                $pointage->anomalies()->create([
                    'type' => $anomaly['type'],
                    'message' => $anomaly['message'],
                    'source' => PointageAnomaly::SOURCE_AUTO,
                ]);

                continue;
            }

            // Résolue mais toujours détectée : la correction n'a pas eu l'effet
            // escompté, l'anomalie reprend sa place.
            if ($existing->status === PointageAnomaly::STATUS_RESOLVED) {
                $existing->update([
                    'status' => PointageAnomaly::STATUS_OPEN,
                    'resolved_at' => null,
                    'resolved_by' => null,
                    'resolution_note' => null,
                ]);
            }
        }

        $stale = $pointage->anomalies()
            ->whereIn('source', [PointageAnomaly::SOURCE_AUTO, PointageAnomaly::SOURCE_SCANNER])
            ->where('status', PointageAnomaly::STATUS_OPEN)
            ->whereNotIn('type', $detectedTypes)
            ->get();

        foreach ($stale as $anomaly) {
            // « Départ non pointé » ne vaut que tant que le départ est absent ;
            // tant qu'il l'est, le constat du balayage reste entier.
            if ($anomaly->type === AnomalyDetector::MISSING_DEPARTURE && $pointage->departure_time === null) {
                continue;
            }

            $anomaly->update([
                'status' => PointageAnomaly::STATUS_RESOLVED,
                'resolved_at' => now(),
                'resolved_by' => null,
                'resolution_note' => 'Levée par correction du pointage.',
            ]);
        }

        $this->recomputeStatus($pointage);
    }

    /**
     * Une autre mission de l'employé chevauche celle-ci ? L'unicité de la
     * mission ouverte ne protège pas d'un départ pointé avec retard, ni des
     * saisies d'administration : deux présences simultanées sont impossible à
     * honnêteté, et le gestionnaire doit le voir.
     *
     * @return array{type: string, message: string}|null
     */
    private function overlappingMission(PointageSession $pointage): ?array
    {
        $start = $pointage->arrival_timestamp;
        $end = $pointage->departure_timestamp ?? now();

        if ($start === null) {
            return null;
        }

        $other = PointageSession::query()
            ->withoutGlobalScope('tenant')
            ->where('tenant_id', $pointage->tenant_id)
            ->where('employee_id', $pointage->employee_id)
            ->whereKeyNot($pointage->getKey())
            ->where('arrival_timestamp', '<', $end)
            ->where(function (Builder $query) use ($start) {
                $query->whereNull('departure_timestamp')
                    ->orWhere('departure_timestamp', '>', $start);
            })
            ->orderBy('arrival_timestamp')
            ->first(['arrival_time']);

        if ($other === null) {
            return null;
        }

        return [
            'type' => AnomalyDetector::OVERLAPPING_MISSION,
            'message' => 'Chevauchement avec une autre mission de '.substr((string) $other->arrival_time, 0, 5).'.',
        ];
    }

    /**
     * Le mois civil du pointage est-il clôturé en paie ? Un pointage figé qu'on
     * corrige quand même est un événement d'audit : la paie de ce mois a déjà
     * pu partir sur ce fondement.
     */
    private function periodIsClosed(PointageSession $pointage): bool
    {
        return PayrollPeriod::query()
            ->withoutGlobalScope('tenant')
            ->where('tenant_id', $pointage->tenant_id)
            ->where('period', $pointage->date->format('Y-m'))
            ->where('status', 'closed')
            ->exists();
    }

    /**
     * Le statut du pointage suit ses anomalies ouvertes : tant qu'il en reste
     * une, la mission est signalée ; quand elles sont toutes traitées, elle
     * redevient ce que ses horaires disent.
     */
    public function recomputeStatus(PointageSession $pointage): void
    {
        $hasOpen = $pointage->anomalies()
            ->where('status', PointageAnomaly::STATUS_OPEN)
            ->exists();

        if ($hasOpen) {
            if ($pointage->status !== 'anomaly') {
                $pointage->update(['status' => 'anomaly']);
            }

            return;
        }

        if ($pointage->status === 'anomaly') {
            $pointage->update([
                'status' => $pointage->departure_time !== null ? 'completed' : 'in_progress',
            ]);
        }
    }

    /**
     * Réglages du tenant qui gouvernent la détection. Les valeurs de repli sont
     * celles de la table, pour qu'un tenant absent ne rende pas la détection
     * muette.
     *
     * @return array<string, mixed>
     */
    private function tenantSettings(string $tenantId): array
    {
        $settings = Tenant::query()
            ->whereKey($tenantId)
            ->first([
                'signature_required',
                'geolocation_required',
                'standard_start_time',
                'late_threshold_minutes',
                'min_duration_minutes',
            ]);

        return [
            'signature_required' => (bool) ($settings->signature_required ?? true),
            'geolocation_required' => (bool) ($settings->geolocation_required ?? true),
            'standard_start_time' => (string) ($settings->standard_start_time ?? '08:00:00'),
            'late_threshold_minutes' => (int) ($settings->late_threshold_minutes ?? 15),
            'min_duration_minutes' => (int) ($settings->min_duration_minutes ?? 60),
        ];
    }

    /**
     * Réglages de détection enrichis de l'heure de début propre à l'employé,
     * qui prime sur celle du tenant : les horaires décalés et de nuit ne sont
     * pas des retards.
     *
     * @return array<string, mixed>
     */
    private function latenessSettings(string $tenantId, string $employeeId): array
    {
        $settings = $this->tenantSettings($tenantId);

        $employeeStart = User::query()->whereKey($employeeId)->value('standard_start_time');

        if ($employeeStart !== null && $employeeStart !== '') {
            $settings['standard_start_time'] = (string) $employeeStart;
        }

        return $settings;
    }

    /**
     * Heure sur laquelle la règle de retard s'applique.
     *
     * Le téléphone transmet l'heure affichée au pointage, sans certificat : elle
     * n'est retenue que si elle se situe sur le même jour civil que la réception.
     * Sinon — absence, incohérence, ou synchronisation hors-ligne le lendemain —
     * c'est l'heure officielle de réception qui juge.
     */
    private function latenessTime(
        string $receptionDate,
        ?string $capturedTime,
        ?string $capturedDate,
        string $officialTime,
    ): string {
        if ($capturedTime !== null && $capturedDate === $receptionDate) {
            return $capturedTime;
        }

        return $officialTime;
    }

    /**
     * La fiche d'un pointage n'est lisible que par son employé, ou par qui peut
     * lister tous les pointages.
     */
    public function find(Context $context, string $id): Model
    {
        $pointage = $this->pointage($context, $id);

        $this->denyOthers($context, (string) $pointage->employee_id);

        return $pointage->load($this->detailRelations);
    }

    protected function applyFilters(Builder $query, Criteria $criteria, Context $context): void
    {
        foreach (['employee_id', 'beneficiary_id', 'status'] as $column) {
            if ($value = $criteria->text($column)) {
                $query->where($column, $value);
            }
        }

        if ($from = $criteria->text('du')) {
            $query->whereDate('date', '>=', $from);
        }

        if ($to = $criteria->text('au')) {
            $query->whereDate('date', '<=', $to);
        }

        if ($criteria->flag('ouvertes')) {
            $query->open();
        }
    }

    protected function beforeCreate(Context $context, array $data): array
    {
        $tenantId = (string) $data['tenant_id'];

        $employee = $this->targetEmployee($context, $data['employee_id'] ?? null, $tenantId);

        $this->requireTenantBeneficiary($data['beneficiary_id'] ?? null, $tenantId);

        $data['employee_id'] = $employee->getKey();
        $data['employee_name'] ??= $employee->full_name;

        return $data;
    }

    protected function beforeUpdate(Context $context, Model $model, array $data): array
    {
        // L'employé d'un pointage ne se réattribue pas après coup.
        unset($data['employee_id']);

        // Une heure d'arrivée corrigée par l'administration devient la référence
        // officielle : la prétention capturée sur le téléphone ne s'y oppose plus.
        if (array_key_exists('arrival_time', $data)) {
            $data['arrival_captured_time'] = null;
            $data['arrival_captured_date'] = null;
        }

        $this->requireTenantBeneficiary($data['beneficiary_id'] ?? null, (string) $model->tenant_id);

        return $data;
    }

    /**
     * Employé pour lequel le pointage est enregistré.
     *
     * Qui ne peut pas lister tous les pointages est confiné aux siens. L'employé
     * visé doit appartenir au tenant du pointage : la règle exists: de
     * validation ne porte que sur la table users, sans cloisonnement, et un
     * super_admin ne se voit appliquer aucun scope global.
     */
    private function targetEmployee(Context $context, ?string $requested, string $tenantId): User
    {
        $self = (string) $context->actor->getKey();
        $forOthers = $context->can('pointages.list');

        if (! $forOthers && $requested !== null && $requested !== $self) {
            throw new AccessDenied('FORBIDDEN', 'Vous ne pouvez pointer que pour vous-même.');
        }

        $employeeId = $forOthers ? ($requested ?? $self) : $self;

        $employee = User::query()->where('tenant_id', $tenantId)->find($employeeId);

        if ($employee === null) {
            throw new RuleViolation(
                'EMPLOYEE_OUTSIDE_TENANT',
                "Cet employé n'appartient pas au tenant du pointage.",
            );
        }

        return $employee;
    }

    /**
     * Le bénéficiaire visité doit relever du tenant du pointage.
     */
    private function requireTenantBeneficiary(?string $beneficiaryId, string $tenantId): void
    {
        $this->requireSameTenant(
            Beneficiary::class,
            $beneficiaryId,
            $tenantId,
            'BENEFICIARY_OUTSIDE_TENANT',
            "Ce bénéficiaire n'appartient pas au tenant du pointage.",
        );
    }

    private function denyOthers(Context $context, string $employeeId): void
    {
        if (! $context->can('pointages.list') && ! $context->isActor($employeeId)) {
            throw new AccessDenied('FORBIDDEN', 'Ce pointage appartient à un autre employé.');
        }
    }
}

<?php

namespace App\Services\Reports;

use App\Models\PointageSession;
use App\Models\Tenant;

/**
 * Constitue le contenu d'un rapport de pointages : les lignes, les
 * statistiques et l'en-tête.
 *
 * Le cloisonnement est ici explicite plutôt que délégué au trait : la
 * génération tourne dans une file, sans utilisateur authentifié, donc sans
 * portée globale pour la filtrer. Le tenant est passé et le filtre est écrit.
 */
class ReportContentService
{
    /** Colonnes lues : les signatures et les photos sont lourdes, on choisit. */
    private const COLUMNS = [
        'date',
        'employee_name',
        'location',
        'arrival_time',
        'departure_time',
        'duration_minutes',
        'status',
        'arrival_beneficiary_name',
        'departure_beneficiary_name',
        'arrival_address',
        'departure_address',
    ];

    private const STATUS_LABELS = [
        'not_started' => 'Non démarré',
        'in_progress' => 'En cours',
        'completed' => 'Terminé',
        'anomaly' => 'Anomalie',
    ];

    private const DEFAULT_OPTIONS = [
        'include_signatures' => true,
        'include_statistics' => true,
    ];

    public function __construct(private readonly ReportStatistics $statistics) {}

    /**
     * @param  list<string>  $employeeIds  vide : tous les employés du tenant
     * @param  array<string, bool>  $options
     * @return array<string, mixed>
     */
    public function build(Tenant $tenant, string $start, string $end, array $employeeIds = [], array $options = []): array
    {
        $options = array_merge(self::DEFAULT_OPTIONS, $options);
        $rows = $this->rows($tenant, $start, $end, $employeeIds, (bool) $options['include_signatures']);

        return [
            'tenant' => [
                'name' => (string) $tenant->name,
                'code' => $tenant->code,
            ],
            'period' => ['start' => $start, 'end' => $end],
            'generatedAt' => now()->format('d/m/Y H:i'),
            'rows' => $rows,
            'stats' => $this->statistics->compute(
                $rows,
                (string) ($tenant->standard_start_time ?? '08:00'),
                (int) ($tenant->late_threshold_minutes ?? 15),
            ),
            'perEmployee' => $this->statistics->perEmployee($rows),
            'options' => $options,
        ];
    }

    /**
     * @param  list<string>  $employeeIds
     * @return list<array<string, mixed>>
     */
    private function rows(Tenant $tenant, string $start, string $end, array $employeeIds, bool $withSignatures): array
    {
        $columns = self::COLUMNS;

        if ($withSignatures) {
            $columns[] = 'arrival_employee_signature';
            $columns[] = 'departure_employee_signature';
        }

        $query = PointageSession::query()
            ->allTenants()
            ->where('tenant_id', $tenant->getKey())
            ->whereBetween('date', [$start, $end])
            ->orderBy('date')
            ->orderBy('arrival_time');

        if ($employeeIds !== []) {
            $query->whereIn('employee_id', $employeeIds);
        }

        return $query->get($columns)
            ->map(fn (PointageSession $session) => $this->row($session, $withSignatures))
            ->all();
    }

    /**
     * @return array<string, mixed>
     */
    private function row(PointageSession $session, bool $withSignatures): array
    {
        $arrival = $this->time($session->arrival_time);
        $departure = $this->time($session->departure_time);
        $status = (string) $session->status;

        return [
            'date' => $session->date->format('d/m/Y'),
            'employee_name' => (string) $session->employee_name,
            'beneficiary_name' => $session->arrival_beneficiary_name ?? $session->departure_beneficiary_name,
            'arrival_time' => $arrival,
            'departure_time' => $departure,
            // La durée vient de la colonne calculée par MySQL quand elle
            // existe ; sinon elle est recalculée sur les heures déclarées.
            'duration_minutes' => $this->durationMinutes($session, $arrival, $departure),
            'duration' => $this->duration($session, $arrival, $departure),
            'status' => $status,
            'status_label' => self::STATUS_LABELS[$status] ?? $status,
            'location' => $session->location ?? $session->arrival_address ?? $session->departure_address,
            'arrival_signature' => $withSignatures ? $session->arrival_employee_signature : null,
            'departure_signature' => $withSignatures ? $session->departure_employee_signature : null,
        ];
    }

    private function durationMinutes(PointageSession $session, ?string $arrival, ?string $departure): ?int
    {
        if ($session->duration_minutes !== null) {
            return (int) $session->duration_minutes;
        }

        if ($arrival === null || $departure === null) {
            return null;
        }

        return $this->statistics->elapsedMinutes($arrival, $departure);
    }

    private function duration(PointageSession $session, ?string $arrival, ?string $departure): ?string
    {
        $minutes = $this->durationMinutes($session, $arrival, $departure);

        return $minutes === null ? null : $this->statistics->humanize($minutes);
    }

    /**
     * MySQL rend « 08:30:00 » ; le rapport n'affiche pas les secondes.
     */
    private function time(?string $time): ?string
    {
        return $time === null ? null : mb_substr($time, 0, 5);
    }
}

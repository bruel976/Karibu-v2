<?php

namespace App\Services\Reports;

/**
 * Statistiques d'un rapport de pointages.
 *
 * Classe pure : elle ne connaît ni la base ni HTTP, ce qui la rend vérifiable
 * cas par cas. Les retards se lisent sur l'heure d'arrivée déclarée, pas sur
 * l'horodatage : c'est l'heure que l'employé et le bénéficiaire ont vue.
 */
class ReportStatistics
{
    /**
     * @param  list<array<string, mixed>>  $rows
     * @return array<string, int|string>
     */
    public function compute(array $rows, string $standardStart, int $lateThresholdMinutes): array
    {
        $totalMinutes = 0;
        $late = 0;
        $anomalies = 0;
        $open = 0;

        foreach ($rows as $row) {
            $arrival = $row['arrival_time'] ?? null;
            $departure = $row['departure_time'] ?? null;

            if (is_string($arrival) && is_string($departure)) {
                $totalMinutes += $this->elapsedMinutes($arrival, $departure);
            } else {
                $open++;
            }

            if (($row['status'] ?? null) === 'anomaly') {
                $anomalies++;
            }

            if (is_string($arrival) && $this->isLate($arrival, $standardStart, $lateThresholdMinutes)) {
                $late++;
            }
        }

        return [
            'pointages' => count($rows),
            'total_minutes' => $totalMinutes,
            'total_hours' => $this->humanize($totalMinutes),
            'late' => $late,
            'anomalies' => $anomalies,
            // Missions dont le départ n'a pas été pointé : leur durée ne compte
            // pas, et le dire évite de faire passer un total pour incomplet.
            'open' => $open,
        ];
    }

    /**
     * Récapitulatif par employé, dans l'ordre décroissant du temps passé.
     *
     * @param  list<array<string, mixed>>  $rows
     * @return list<array<string, int|string>>
     */
    public function perEmployee(array $rows): array
    {
        $totals = [];

        foreach ($rows as $row) {
            $name = (string) ($row['employee_name'] ?? '');
            $totals[$name] ??= ['employee_name' => $name, 'pointages' => 0, 'minutes' => 0];
            $totals[$name]['pointages']++;

            $arrival = $row['arrival_time'] ?? null;
            $departure = $row['departure_time'] ?? null;

            if (is_string($arrival) && is_string($departure)) {
                $totals[$name]['minutes'] += $this->elapsedMinutes($arrival, $departure);
            }
        }

        $totals = array_values($totals);

        usort($totals, fn (array $a, array $b) => $b['minutes'] <=> $a['minutes']);

        return array_map(
            fn (array $line) => $line + ['hours' => $this->humanize($line['minutes'])],
            $totals,
        );
    }

    /**
     * Minutes écoulées entre deux heures de la même journée. Un départ
     * antérieur à l'arrivée ne rend pas une durée négative : il rend zéro.
     */
    public function elapsedMinutes(string $arrival, string $departure): int
    {
        return max(0, $this->minutesOfDay($departure) - $this->minutesOfDay($arrival));
    }

    public function humanize(int $minutes): string
    {
        return intdiv($minutes, 60).'h'.str_pad((string) ($minutes % 60), 2, '0', STR_PAD_LEFT);
    }

    private function isLate(string $arrival, string $standardStart, int $thresholdMinutes): bool
    {
        return $this->minutesOfDay($arrival) > $this->minutesOfDay($standardStart) + $thresholdMinutes;
    }

    /**
     * Accepte « 08:30 » comme « 08:30:00 » : la base rend des heures MySQL,
     * les réglages du tenant en portent parfois la forme courte.
     */
    private function minutesOfDay(string $time): int
    {
        $parts = array_map('intval', explode(':', $time));

        return ($parts[0] ?? 0) * 60 + ($parts[1] ?? 0);
    }
}

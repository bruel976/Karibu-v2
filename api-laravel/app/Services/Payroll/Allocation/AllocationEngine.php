<?php

namespace App\Services\Payroll\Allocation;

/**
 * Ventilation des vacations d'un employé en rubriques canoniques.
 *
 * Fonction pure et déterministe : aucune entrée-sortie, aucune horloge. C'est
 * volontaire — la paie doit pouvoir être rejouée à l'identique et testée sans
 * base de données.
 *
 * Le découpage se fait minute par minute. C'est plus coûteux qu'un calcul par
 * intervalles, mais c'est ce qui rend la partition exclusive : une minute
 * travaillée alimente une seule rubrique, et deux vacations qui se chevauchent
 * ne la comptent pas deux fois.
 *
 * Portage du moteur de l'API Express (ventilation.engine.ts), à l'identique :
 * les deux piles doivent produire la même paie sur les mêmes pointages.
 */
final class AllocationEngine
{
    public const MINUTES_PER_DAY = 1440;

    /** 21:00 */
    public const DEFAULT_NIGHT_START = 1260;

    /** 06:00 */
    public const DEFAULT_NIGHT_END = 360;

    public const DEFAULT_MAX_TRAVEL_GAP = 60;

    /**
     * @param  list<Intervention>  $interventions  vacations d'un SEUL employé
     * @param  array<string, mixed>  $options
     * @return array{elements: list<array{code: string, minutes: int, unit: string}>, meta: array<string, mixed>}
     */
    public function allocate(array $interventions, array $options = []): array
    {
        $nightStart = (int) ($options['night_start'] ?? self::DEFAULT_NIGHT_START);
        $nightEnd = (int) ($options['night_end'] ?? self::DEFAULT_NIGHT_END);
        $holidays = $options['holidays'] ?? [];
        $maxTravelGap = (int) ($options['max_travel_gap'] ?? self::DEFAULT_MAX_TRAVEL_GAP);
        $targetMonth = $options['target_month'] ?? null;
        $quotaPeriod = $options['quota_period'] ?? null;
        $contractType = $options['contract_type'] ?? null;

        $normal = 0;
        $night = 0;
        $sunday = 0;
        $holiday = 0;

        // Le quota hebdomadaire se calcule sur le volume ENTIER de chaque semaine
        // ISO, même hors mois cible : l'appelant fournit des semaines complètes.
        $weekly = $quotaPeriod === 'hebdomadaire';
        $volumeByWeek = [];
        $thursdayMonthByWeek = [];

        // Minutes calendaires déjà comptées : un employé ne travaille pas deux
        // fois la même minute, même si deux vacations se recouvrent.
        $counted = [];

        $cachedDate = '';
        $isHoliday = false;
        $isSunday = false;
        $week = '';
        $inTargetMonth = true;

        foreach ($interventions as $intervention) {
            $total = $intervention->minutes();

            for ($i = 0; $i < $total; $i++) {
                $absolute = $intervention->startMinute + $i;
                $dayOffset = intdiv($absolute, self::MINUTES_PER_DAY);
                $minuteOfDay = $absolute % self::MINUTES_PER_DAY;
                $date = $dayOffset === 0
                    ? $intervention->date
                    : self::addDays($intervention->date, $dayOffset);

                $key = self::daysSinceEpoch($date) * self::MINUTES_PER_DAY + $minuteOfDay;

                if (isset($counted[$key])) {
                    continue;
                }

                $counted[$key] = true;

                if ($date !== $cachedDate) {
                    $cachedDate = $date;
                    $isHoliday = isset($holidays[$date]);
                    $isSunday = self::dayOfWeek($date) === 0;
                    // Attribution calendaire : une minute ne compte pour le mois
                    // que si sa date réelle y appartient. Les minutes d'après
                    // minuit d'une vacation de fin de mois basculent donc au mois
                    // suivant.
                    $inTargetMonth = $targetMonth === null || substr($date, 0, 7) === $targetMonth;

                    if ($weekly) {
                        $week = self::isoWeekKey($date);
                        $thursdayMonthByWeek[$week] ??= substr(self::isoThursday($date), 0, 7);
                    }
                }

                if ($inTargetMonth) {
                    // Priorité férié > dimanche > nuit > normale : une seule
                    // rubrique par minute, jamais de double comptage.
                    if ($isHoliday) {
                        $holiday++;
                    } elseif ($isSunday) {
                        $sunday++;
                    } elseif ($minuteOfDay >= $nightStart || $minuteOfDay < $nightEnd) {
                        $night++;
                    } else {
                        $normal++;
                    }
                }

                if ($weekly) {
                    $volumeByWeek[$week] = ($volumeByWeek[$week] ?? 0) + 1;
                }
            }
        }

        $travel = self::travelMinutes($interventions, $maxTravelGap, $targetMonth);
        $volume = $normal + $night + $sunday + $holiday;

        $quotaMinutes = isset($options['quota_minutes']) && (int) $options['quota_minutes'] > 0
            ? (int) $options['quota_minutes']
            : null;

        $overage = 0;

        if ($quotaMinutes !== null) {
            if ($weekly) {
                // Le dépassement d'une semaine est rattaché au mois qui contient
                // son jeudi, convention ISO 8601.
                foreach ($volumeByWeek as $semaine => $vol) {
                    if ($targetMonth !== null && ($thursdayMonthByWeek[$semaine] ?? null) !== $targetMonth) {
                        continue;
                    }

                    $overage += max(0, $vol - $quotaMinutes);
                }
            } else {
                $overage = max(0, $volume - $quotaMinutes);
            }
        }

        $complementary = 0;
        $overtime = 0;

        // Sans quota ou sans type de contrat, le dépassement n'est pas qualifiable :
        // on le signale dans meta plutôt que de le ranger arbitrairement.
        if ($overage > 0 && $quotaMinutes !== null && $contractType !== null) {
            if ($contractType === 'temps_partiel') {
                $complementary = $overage;
            } elseif ($contractType === 'temps_plein') {
                $overtime = $overage;
            }
        }

        $codes = config('payroll.codes');

        // H_COMP et H_SUP ne s'ajoutent pas aux rubriques de temps : ce sont des
        // qualifications du dépassement, pas des minutes supplémentaires.
        $rubriques = [
            $codes['normal'] => $normal,
            $codes['night'] => $night,
            $codes['sunday'] => $sunday,
            $codes['holiday'] => $holiday,
            $codes['travel'] => $travel,
            $codes['complementary'] => $complementary,
            $codes['overtime'] => $overtime,
        ];

        $elements = [];

        foreach ($rubriques as $code => $minutes) {
            if ($minutes > 0) {
                $elements[] = ['code' => $code, 'minutes' => $minutes, 'unit' => 'HEURE'];
            }
        }

        return [
            'elements' => $elements,
            'meta' => [
                'worked_minutes' => $volume,
                'quota_minutes' => $quotaMinutes,
                'quota_period' => $quotaPeriod,
                'overage_minutes' => $overage,
                'flags' => [
                    'quota_missing' => $quotaMinutes === null,
                    'contract_type_missing' => $contractType === null,
                    'mileage_not_computed' => true,
                ],
            ],
        ];
    }

    /**
     * Temps de déplacement entre deux vacations du même jour d'arrivée.
     *
     * Seul un écart réel dans ]0 ; plafond] compte : un chevauchement n'est pas
     * un trajet, et une longue coupure n'en est pas un non plus. Cette rubrique
     * est hors de la partition des minutes travaillées.
     *
     * @param  list<Intervention>  $interventions
     */
    private static function travelMinutes(array $interventions, int $maxGap, ?string $targetMonth): int
    {
        $byDay = [];

        foreach ($interventions as $intervention) {
            $byDay[$intervention->date][] = $intervention;
        }

        $total = 0;

        foreach ($byDay as $day => $vacations) {
            if ($targetMonth !== null && substr((string) $day, 0, 7) !== $targetMonth) {
                continue;
            }

            usort($vacations, fn (Intervention $a, Intervention $b) => $a->startMinute <=> $b->startMinute);

            for ($i = 1; $i < count($vacations); $i++) {
                $previous = $vacations[$i - 1];
                $gap = $vacations[$i]->startMinute - ($previous->startMinute + $previous->minutes());

                if ($gap > 0 && $gap <= $maxGap) {
                    $total += $gap;
                }
            }
        }

        return $total;
    }

    private static function addDays(string $date, int $days): string
    {
        return gmdate('Y-m-d', self::timestamp($date) + $days * 86400);
    }

    private static function daysSinceEpoch(string $date): int
    {
        return intdiv(self::timestamp($date), 86400);
    }

    /**
     * 0 = dimanche … 6 = samedi, en UTC pour rester déterministe.
     */
    private static function dayOfWeek(string $date): int
    {
        return (int) gmdate('w', self::timestamp($date));
    }

    /**
     * Jeudi de la semaine ISO 8601 : c'est lui qui rattache une semaine à un mois.
     */
    private static function isoThursday(string $date): string
    {
        $isoDay = (int) gmdate('N', self::timestamp($date));

        return gmdate('Y-m-d', self::timestamp($date) + (4 - $isoDay) * 86400);
    }

    private static function isoWeekKey(string $date): string
    {
        return gmdate('o-\WW', self::timestamp(self::isoThursday($date)));
    }

    private static function timestamp(string $date): int
    {
        [$y, $m, $d] = array_map('intval', explode('-', $date));

        return (int) gmmktime(0, 0, 0, $m, $d, $y);
    }
}

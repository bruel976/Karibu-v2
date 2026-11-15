<?php

namespace App\Services\Payroll\Allocation;

/**
 * Jours fériés applicables à Mayotte : les fériés nationaux, l'abolition de
 * l'esclavage du 27 avril, et les mobiles dérivés de Pâques.
 *
 * Le calcul de Pâques est explicite plutôt que confié à easter_date() : il ne
 * dépend d'aucune extension PHP et reproduit exactement celui de l'API Express,
 * pour que les deux piles ventilent les mêmes minutes en heures fériées.
 */
final class Holidays
{
    /**
     * Ensemble des jours fériés de plusieurs années, indexé par 'Y-m-d'.
     *
     * @param  list<int>  $years
     * @return array<string, true>
     */
    public static function forYears(array $years): array
    {
        $jours = [];

        foreach (array_unique($years) as $year) {
            foreach (self::forYear($year) as $jour) {
                $jours[$jour] = true;
            }
        }

        return $jours;
    }

    /**
     * @return list<string>
     */
    public static function forYear(int $year): array
    {
        $fixes = [[1, 1], [5, 1], [5, 8], [7, 14], [8, 15], [11, 1], [11, 11], [12, 25], [4, 27]];

        $jours = [];

        foreach ($fixes as [$mois, $jour]) {
            $jours[] = sprintf('%04d-%02d-%02d', $year, $mois, $jour);
        }

        [$mois, $jour] = self::easter($year);
        $paques = gmmktime(0, 0, 0, $mois, $jour, $year);

        // Lundi de Pâques, Ascension, lundi de Pentecôte.
        foreach ([1, 39, 50] as $decalage) {
            $jours[] = gmdate('Y-m-d', $paques + $decalage * 86400);
        }

        return $jours;
    }

    /**
     * Dimanche de Pâques d'une année, en [mois, jour].
     *
     * @return array{int, int}
     */
    public static function easter(int $year): array
    {
        $a = $year % 19;
        $b = intdiv($year, 100);
        $c = $year % 100;
        $d = intdiv($b, 4);
        $e = $b % 4;
        $f = intdiv($b + 8, 25);
        $g = intdiv($b - $f + 1, 3);
        $h = (19 * $a + $b - $d - $g + 15) % 30;
        $i = intdiv($c, 4);
        $k = $c % 4;
        $l = (32 + 2 * $e + 2 * $i - $h - $k) % 7;
        $m = intdiv($a + 11 * $h + 22 * $l, 451);

        return [intdiv($h + $l - 7 * $m + 114, 31), (($h + $l - 7 * $m + 114) % 31) + 1];
    }
}

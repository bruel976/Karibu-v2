<?php

namespace App\Services\Payroll\Allocation;

/**
 * Une vacation ventilable : sa date d'arrivée et ses minutes de début et de fin.
 *
 * endMinute inférieure ou égale à startMinute signifie que le départ tombe le
 * lendemain — un poste qui franchit minuit.
 */
final readonly class Intervention
{
    public function __construct(
        public string $id,
        public string $date,
        public int $startMinute,
        public int $endMinute,
    ) {}

    /**
     * Durée réelle, franchissement de minuit compris.
     *
     * Arrivée égale au départ vaut zéro : c'est un double-clic, jamais une
     * vacation de vingt-quatre heures.
     */
    public function minutes(): int
    {
        if ($this->endMinute > $this->startMinute) {
            return $this->endMinute - $this->startMinute;
        }

        if ($this->endMinute === $this->startMinute) {
            return 0;
        }

        return AllocationEngine::MINUTES_PER_DAY - $this->startMinute + $this->endMinute;
    }
}

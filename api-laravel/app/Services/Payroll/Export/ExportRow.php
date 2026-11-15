<?php

namespace App\Services\Payroll\Export;

/**
 * Une ligne de paie prête à exporter, telle qu'elle a été figée.
 */
final readonly class ExportRow
{
    public function __construct(
        public ?string $payrollNumber,
        public ?string $payrollFile,
        public ?string $establishment,
        public string $period,
        public string $canonicalCode,
        public int $quantityMinutes,
        public string $unit,
    ) {}
}

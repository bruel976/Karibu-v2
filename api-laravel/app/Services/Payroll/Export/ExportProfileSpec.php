<?php

namespace App\Services\Payroll\Export;

/**
 * Le profil d'export, réduit à ce dont le moteur a besoin.
 *
 * Séparer cette description du modèle Eloquent garde le moteur pur : il se teste
 * sans base, et un modèle proposé par la configuration se rend exactement comme
 * un profil enregistré.
 */
final readonly class ExportProfileSpec
{
    public const FIELDS = [
        'payroll_number', 'target_code', 'canonical_code', 'quantity',
        'quantity_minutes', 'unit', 'period', 'payroll_file', 'establishment',
    ];

    /**
     * @param  list<array<string, mixed>>  $columns
     */
    public function __construct(
        public string $format,
        public string $targetSoftware,
        public array $columns,
        public string $encoding = 'utf-8',
        public string $separator = ';',
        public string $decimalSeparator = ',',
        public int $decimalPlaces = 2,
        public bool $includeHeader = true,
        public string $lineEnding = "\r\n",
    ) {}
}

<?php

namespace App\Services\Payroll\Export;

use OpenSpout\Common\Entity\Row;
use OpenSpout\Writer\XLSX\Options;
use OpenSpout\Writer\XLSX\Writer;

/**
 * Rend les lignes de paie dans le fichier attendu par le logiciel cible.
 *
 * Portage du moteur de l'API Express (export.engine.ts). Le rendu ne dépend que
 * de ses arguments : il se teste sans base, ce qui compte pour un fichier qu'un
 * cabinet de paie va importer tel quel.
 *
 * Les codes non couverts par un mapping sortent avec leur code canonique et un
 * avertissement : mieux vaut un fichier complet à corriger qu'un export refusé.
 */
class ExportEngine
{
    /**
     * @param  list<ExportRow>  $rows
     * @param  array<string, string>  $mappings  code canonique => code cible
     * @return array{content: string, warnings: list<string>}
     */
    public function render(array $rows, ExportProfileSpec $profile, array $mappings): array
    {
        $warnings = [];

        $targetCode = function (ExportRow $row) use ($mappings, &$warnings): string {
            if (isset($mappings[$row->canonicalCode])) {
                return $mappings[$row->canonicalCode];
            }

            $warnings['code non mappé: '.$row->canonicalCode] = true;

            return $row->canonicalCode;
        };

        $content = $profile->format === 'xlsx'
            ? $this->renderXlsx($rows, $profile, $targetCode)
            : $this->renderText($rows, $profile, $targetCode);

        return ['content' => $content, 'warnings' => array_keys($warnings)];
    }

    /**
     * @param  list<ExportRow>  $rows
     * @param  callable(ExportRow): string  $targetCode
     */
    private function renderText(array $rows, ExportProfileSpec $profile, callable $targetCode): string
    {
        $fixed = $profile->format === 'fixed_width';
        $lines = [];

        if ($profile->includeHeader) {
            $headers = array_map(fn (array $column) => (string) ($column['header'] ?? ''), $profile->columns);

            $lines[] = $fixed
                ? $this->joinFixed($headers, $profile->columns)
                : $this->joinCsv($headers, $profile->separator);
        }

        foreach ($rows as $row) {
            $values = $this->values($row, $profile, $targetCode($row));

            $lines[] = $fixed
                ? $this->joinFixed($values, $profile->columns)
                : $this->joinCsv($values, $profile->separator);
        }

        // Terminaison après chaque enregistrement : le fichier est prêt à être
        // consommé, sans dernière ligne tronquée.
        $text = implode('', array_map(fn (string $line) => $line.$profile->lineEnding, $lines));

        return $profile->encoding === 'iso-8859-1'
            ? (string) iconv('UTF-8', 'ISO-8859-1//TRANSLIT', $text)
            : $text;
    }

    /**
     * @param  list<ExportRow>  $rows
     * @param  callable(ExportRow): string  $targetCode
     */
    private function renderXlsx(array $rows, ExportProfileSpec $profile, callable $targetCode): string
    {
        // openspout écrit dans un flux : le classeur passe par un fichier
        // temporaire, que l'on relit puis supprime.
        $path = tempnam(sys_get_temp_dir(), 'payroll-export-').'.xlsx';

        $writer = new Writer(new Options);
        $writer->openToFile($path);

        try {
            if ($profile->includeHeader) {
                $writer->addRow(Row::fromValues(
                    array_map(fn (array $column) => (string) ($column['header'] ?? ''), $profile->columns),
                ));
            }

            foreach ($rows as $row) {
                $code = $targetCode($row);

                // La quantité part en cellule numérique : un tableur ne doit pas
                // avoir à réinterpréter un nombre écrit en texte.
                $writer->addRow(Row::fromValues(array_map(
                    fn (array $column) => ($column['field'] ?? null) === 'quantity'
                        ? round($row->quantityMinutes / 60, $profile->decimalPlaces)
                        : $this->value((string) ($column['field'] ?? ''), $row, $profile, $code),
                    $profile->columns,
                )));
            }
        } finally {
            $writer->close();
        }

        $content = (string) file_get_contents($path);
        @unlink($path);

        return $content;
    }

    /**
     * @return list<string>
     */
    private function values(ExportRow $row, ExportProfileSpec $profile, string $code): array
    {
        return array_map(
            fn (array $column) => $this->value((string) ($column['field'] ?? ''), $row, $profile, $code),
            $profile->columns,
        );
    }

    private function value(string $field, ExportRow $row, ExportProfileSpec $profile, string $code): string
    {
        return match ($field) {
            'payroll_number' => $row->payrollNumber ?? '',
            'target_code' => $code,
            'canonical_code' => $row->canonicalCode,
            'quantity' => $this->number($row->quantityMinutes / 60, $profile),
            'quantity_minutes' => (string) $row->quantityMinutes,
            'unit' => $row->unit,
            'period' => $row->period,
            'payroll_file' => $row->payrollFile ?? '',
            'establishment' => $row->establishment ?? '',
            default => '',
        };
    }

    private function number(float $value, ExportProfileSpec $profile): string
    {
        return number_format($value, $profile->decimalPlaces, $profile->decimalSeparator, '');
    }

    /**
     * @param  list<string>  $values
     */
    private function joinCsv(array $values, string $separator): string
    {
        return implode($separator, array_map(function (string $value) use ($separator): string {
            // Échappement RFC 4180 : guillemets seulement quand c'est nécessaire.
            $doitEchapper = str_contains($value, $separator)
                || str_contains($value, '"')
                || str_contains($value, "\n")
                || str_contains($value, "\r");

            return $doitEchapper ? '"'.str_replace('"', '""', $value).'"' : $value;
        }, $values));
    }

    /**
     * @param  list<string>  $values
     * @param  list<array<string, mixed>>  $columns
     */
    private function joinFixed(array $values, array $columns): string
    {
        $out = '';

        foreach ($values as $i => $value) {
            $column = $columns[$i] ?? [];
            $width = (int) ($column['width'] ?? 0);
            $padding = ($column['padding'] ?? ' ') !== '' ? substr((string) $column['padding'], 0, 1) : ' ';

            if (mb_strlen($value) >= $width) {
                $out .= mb_substr($value, 0, $width);

                continue;
            }

            $fill = str_repeat($padding, $width - mb_strlen($value));

            // Cadrage à droite : le remplissage va à gauche.
            $out .= ($column['align'] ?? 'left') === 'right' ? $fill.$value : $value.$fill;
        }

        return $out;
    }
}

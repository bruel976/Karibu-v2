<?php

namespace App\Services\Reports;

use Barryvdh\DomPDF\Facade\Pdf;
use OpenSpout\Common\Entity\Row;
use OpenSpout\Writer\XLSX\Options;
use OpenSpout\Writer\XLSX\Writer;

/**
 * Rendu d'un rapport de pointages en PDF ou en classeur.
 *
 * Le contenu reçu est déjà constitué : ce moteur ne lit pas la base, il met en
 * forme. Il se teste donc sur des tableaux, sans tenant ni pointage.
 *
 * L'API Express acceptait le format « excel » mais produisait un PDF dans tous
 * les cas ; ici le classeur est réellement écrit, avec openspout déjà présent
 * pour les exports de paie.
 */
class ReportRenderer
{
    public const MIME_PDF = 'application/pdf';

    public const MIME_XLSX = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

    /**
     * @param  array<string, mixed>  $content
     */
    public function render(array $content, string $format): string
    {
        return $format === 'xlsx' ? $this->xlsx($content) : $this->pdf($content);
    }

    public function mimeType(string $format): string
    {
        return $format === 'xlsx' ? self::MIME_XLSX : self::MIME_PDF;
    }

    /**
     * @param  array<string, mixed>  $content
     */
    private function pdf(array $content): string
    {
        return Pdf::loadView('reports.pointages', $content)
            // Le tableau porte jusqu'à neuf colonnes, dont deux images : le
            // portrait les écraserait.
            ->setPaper('a4', 'landscape')
            ->output();
    }

    /**
     * Une feuille par rapport : l'en-tête, puis une ligne par pointage. Les
     * signatures ne sont pas reprises — une image dans une cellule ne se relit
     * pas, et un classeur sert à recalculer, pas à faire foi.
     *
     * @param  array<string, mixed>  $content
     */
    private function xlsx(array $content): string
    {
        $path = tempnam(sys_get_temp_dir(), 'report-').'.xlsx';

        $writer = new Writer(new Options);
        $writer->openToFile($path);

        try {
            $writer->addRow(Row::fromValues([
                'Date', 'Employé', 'Bénéficiaire', 'Arrivée', 'Départ', 'Minutes', 'Statut', 'Lieu',
            ]));

            foreach ($content['rows'] as $row) {
                $writer->addRow(Row::fromValues([
                    $row['date'],
                    $row['employee_name'],
                    $row['beneficiary_name'] ?? '',
                    $row['arrival_time'] ?? '',
                    $row['departure_time'] ?? '',
                    // La durée part en nombre : c'est la colonne qu'un tableur
                    // aura à additionner.
                    $row['duration_minutes'] ?? '',
                    $row['status_label'],
                    $row['location'] ?? '',
                ]));
            }
        } finally {
            $writer->close();
        }

        $bytes = (string) file_get_contents($path);
        @unlink($path);

        return $bytes;
    }
}

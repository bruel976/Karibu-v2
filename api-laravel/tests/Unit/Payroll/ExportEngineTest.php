<?php

namespace Tests\Unit\Payroll;

use App\Services\Payroll\Export\ExportEngine;
use App\Services\Payroll\Export\ExportProfileSpec;
use App\Services\Payroll\Export\ExportRow;
use Tests\TestCase;
use ZipArchive;

/**
 * Le rendu ne dépend que de ses arguments : ces tests se passent de base, et
 * vérifient le fichier au caractère près.
 */
class ExportEngineTest extends TestCase
{
    private ExportEngine $engine;

    protected function setUp(): void
    {
        parent::setUp();

        $this->engine = new ExportEngine;
    }

    private function row(string $code = 'H_NORM', int $minutes = 480, ?string $number = 'MAT007'): ExportRow
    {
        return new ExportRow($number, 'D001', 'Mamoudzou', '2026-08', $code, $minutes, 'HEURE');
    }

    /**
     * @param  list<array<string, mixed>>  $columns
     */
    private function spec(string $format, array $columns, array $options = []): ExportProfileSpec
    {
        return new ExportProfileSpec(
            format: $format,
            targetSoftware: $options['software'] ?? 'generic',
            columns: $columns,
            encoding: $options['encoding'] ?? 'utf-8',
            separator: $options['separator'] ?? ';',
            decimalSeparator: $options['decimal'] ?? ',',
            decimalPlaces: $options['places'] ?? 2,
            includeHeader: $options['header'] ?? true,
            lineEnding: $options['eol'] ?? "\r\n",
        );
    }

    public function test_le_csv_porte_son_entete_et_ses_valeurs(): void
    {
        $spec = $this->spec('csv', [
            ['field' => 'payroll_number', 'header' => 'Matricule'],
            ['field' => 'target_code', 'header' => 'Code'],
            ['field' => 'quantity', 'header' => 'Quantite'],
        ]);

        $result = $this->engine->render([$this->row()], $spec, ['H_NORM' => 'HN01']);

        $this->assertSame("Matricule;Code;Quantite\r\nMAT007;HN01;8,00\r\n", $result['content']);
        $this->assertSame([], $result['warnings']);
    }

    public function test_l_entete_peut_etre_omis(): void
    {
        $spec = $this->spec('csv', [['field' => 'target_code', 'header' => 'Code']], ['header' => false]);

        $result = $this->engine->render([$this->row()], $spec, ['H_NORM' => 'HN01']);

        $this->assertSame("HN01\r\n", $result['content']);
    }

    public function test_un_code_non_mappe_sort_tel_quel_avec_un_avertissement(): void
    {
        $spec = $this->spec('csv', [['field' => 'target_code', 'header' => 'Code']], ['header' => false]);

        $result = $this->engine->render([$this->row('H_NUIT')], $spec, ['H_NORM' => 'HN01']);

        // Le fichier reste exploitable, l'anomalie est signalée.
        $this->assertSame("H_NUIT\r\n", $result['content']);
        $this->assertSame(['code non mappé: H_NUIT'], $result['warnings']);
    }

    public function test_l_avertissement_de_code_non_mappe_ne_se_repete_pas(): void
    {
        $spec = $this->spec('csv', [['field' => 'target_code', 'header' => 'Code']], ['header' => false]);

        $result = $this->engine->render(
            [$this->row('H_NUIT'), $this->row('H_NUIT'), $this->row('H_DIM')],
            $spec,
            [],
        );

        $this->assertSame(['code non mappé: H_NUIT', 'code non mappé: H_DIM'], $result['warnings']);
    }

    public function test_le_csv_echappe_selon_la_rfc_4180(): void
    {
        $spec = $this->spec('csv', [['field' => 'establishment', 'header' => 'Etab']], ['header' => false]);
        $row = new ExportRow('MAT1', 'D1', 'Kaweni; "Nord"', '2026-08', 'H_NORM', 60, 'HEURE');

        $result = $this->engine->render([$row], $spec, []);

        $this->assertSame("\"Kaweni; \"\"Nord\"\"\"\r\n", $result['content']);
    }

    public function test_le_separateur_decimal_et_les_decimales_suivent_le_profil(): void
    {
        $spec = $this->spec(
            'csv',
            [['field' => 'quantity', 'header' => 'Q']],
            ['header' => false, 'decimal' => '.', 'places' => 3],
        );

        // 90 minutes = 1,5 heure.
        $result = $this->engine->render([$this->row('H_NORM', 90)], $spec, []);

        $this->assertSame("1.500\r\n", $result['content']);
    }

    public function test_la_largeur_fixe_cadre_tronque_et_remplit(): void
    {
        $spec = $this->spec('fixed_width', [
            ['field' => 'payroll_number', 'header' => 'Mat', 'width' => 6, 'align' => 'left', 'padding' => ' '],
            ['field' => 'quantity', 'header' => 'Qte', 'width' => 8, 'align' => 'right', 'padding' => '0'],
        ], ['header' => false]);

        $result = $this->engine->render([$this->row('H_NORM', 480, 'MATRICULE-TROP-LONG')], $spec, []);

        // Matricule tronqué à 6, quantité cadrée à droite sur 8 avec des zéros.
        $this->assertSame("MATRIC00008,00\r\n", $result['content']);
    }

    public function test_l_encodage_iso_8859_1_est_respecte(): void
    {
        $spec = $this->spec('csv', [['field' => 'establishment', 'header' => 'E']], ['header' => false, 'encoding' => 'iso-8859-1']);
        $row = new ExportRow('M', null, 'Bandrélé', '2026-08', 'H_NORM', 60, 'HEURE');

        $result = $this->engine->render([$row], $spec, []);

        // Le é occupe un seul octet en latin1, deux en utf-8.
        $this->assertSame("Bandr\xE9l\xE9\r\n", $result['content']);
    }

    public function test_le_xlsx_est_un_classeur_valide_avec_la_quantite_en_nombre(): void
    {
        $spec = $this->spec('xlsx', [
            ['field' => 'payroll_number', 'header' => 'Matricule'],
            ['field' => 'quantity', 'header' => 'Quantite'],
        ]);

        $result = $this->engine->render([$this->row('H_NORM', 480)], $spec, []);

        $this->assertStringStartsWith('PK', $result['content']);

        $path = tempnam(sys_get_temp_dir(), 'test-xlsx-');
        file_put_contents($path, $result['content']);

        $zip = new ZipArchive;
        $this->assertTrue($zip->open($path) === true);

        $sheet = (string) $zip->getFromName('xl/worksheets/sheet1.xml');
        $zip->close();
        @unlink($path);

        // La quantité est une cellule numérique, pas une chaîne partagée.
        $this->assertStringContainsString('<v>8</v>', $sheet);

        // L'en-tête et le matricule sont écrits en texte dans la feuille :
        // openspout inscrit les chaînes en ligne plutôt qu'en table partagée.
        $this->assertStringContainsString('Matricule', $sheet);
        $this->assertStringContainsString('MAT007', $sheet);
    }
}

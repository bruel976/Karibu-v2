<?php

namespace Tests\Unit\Reports;

use App\Services\Reports\ReportStatistics;
use PHPUnit\Framework\TestCase;

/**
 * Statistiques d'un rapport. Classe pure : aucun accès à la base, donc ces cas
 * décrivent la règle et rien d'autre.
 */
class ReportStatisticsTest extends TestCase
{
    private ReportStatistics $stats;

    protected function setUp(): void
    {
        parent::setUp();

        $this->stats = new ReportStatistics;
    }

    private function row(?string $arrival, ?string $departure, string $status = 'completed', string $name = 'Anrifia M.'): array
    {
        return [
            'arrival_time' => $arrival,
            'departure_time' => $departure,
            'status' => $status,
            'employee_name' => $name,
        ];
    }

    public function test_le_total_additionne_les_missions_closes(): void
    {
        $result = $this->stats->compute([
            $this->row('08:00', '12:00'),
            $this->row('13:30', '17:15'),
        ], '08:00', 15);

        $this->assertSame(2, $result['pointages']);
        $this->assertSame(465, $result['total_minutes']);
        $this->assertSame('7h45', $result['total_hours']);
    }

    public function test_une_mission_sans_depart_est_comptee_a_part_et_non_dans_le_total(): void
    {
        $result = $this->stats->compute([
            $this->row('08:00', '12:00'),
            $this->row('14:00', null, 'in_progress'),
        ], '08:00', 15);

        $this->assertSame(240, $result['total_minutes']);
        $this->assertSame(1, $result['open']);
        $this->assertSame(2, $result['pointages']);
    }

    public function test_le_retard_se_mesure_au_dela_du_seuil_de_tolerance(): void
    {
        $result = $this->stats->compute([
            // Pile à l'heure, et pile sur le seuil : ni l'un ni l'autre n'est
            // un retard.
            $this->row('08:00', '12:00'),
            $this->row('08:15', '12:00'),
            $this->row('08:16', '12:00'),
        ], '08:00', 15);

        $this->assertSame(1, $result['late']);
    }

    public function test_le_seuil_accepte_l_heure_longue_des_reglages(): void
    {
        $result = $this->stats->compute([$this->row('08:20', '12:00')], '08:00:00', 15);

        $this->assertSame(1, $result['late']);
    }

    public function test_les_anomalies_sont_denombrees(): void
    {
        $result = $this->stats->compute([
            $this->row('08:00', '12:00', 'anomaly'),
            $this->row('08:00', '12:00', 'completed'),
        ], '08:00', 15);

        $this->assertSame(1, $result['anomalies']);
    }

    public function test_un_depart_anterieur_a_l_arrivee_ne_rend_pas_une_duree_negative(): void
    {
        $this->assertSame(0, $this->stats->elapsedMinutes('12:00', '08:00'));
    }

    public function test_le_recapitulatif_par_employe_est_trie_par_temps_decroissant(): void
    {
        $lines = $this->stats->perEmployee([
            $this->row('08:00', '09:00', 'completed', 'Bacar'),
            $this->row('08:00', '12:00', 'completed', 'Anrifia'),
            $this->row('13:00', '14:30', 'completed', 'Bacar'),
        ]);

        $this->assertSame(['Anrifia', 'Bacar'], array_column($lines, 'employee_name'));
        $this->assertSame(240, $lines[0]['minutes']);
        $this->assertSame(2, $lines[1]['pointages']);
        $this->assertSame('2h30', $lines[1]['hours']);
    }

    public function test_les_minutes_sont_rendues_en_heures_lisibles(): void
    {
        $this->assertSame('0h05', $this->stats->humanize(5));
        $this->assertSame('1h00', $this->stats->humanize(60));
        $this->assertSame('10h01', $this->stats->humanize(601));
    }
}

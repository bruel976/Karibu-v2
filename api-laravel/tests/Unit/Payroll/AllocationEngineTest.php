<?php

namespace Tests\Unit\Payroll;

use App\Services\Payroll\Allocation\AllocationEngine;
use App\Services\Payroll\Allocation\Holidays;
use App\Services\Payroll\Allocation\Intervention;
use Tests\TestCase;

/**
 * Le moteur de ventilation est pur : ces tests ne touchent pas la base et
 * pinaillent les règles de paie, là où une erreur coûte cher.
 */
class AllocationEngineTest extends TestCase
{
    private AllocationEngine $engine;

    protected function setUp(): void
    {
        parent::setUp();

        $this->engine = new AllocationEngine;
    }

    /**
     * @param  list<Intervention>  $interventions
     * @param  array<string, mixed>  $options
     * @return array<string, int>
     */
    private function minutes(array $interventions, array $options = []): array
    {
        $result = $this->engine->allocate($interventions, $options + ['target_month' => '2026-08']);

        return array_column($result['elements'], 'minutes', 'code');
    }

    private function vacation(string $date, string $from, string $to, string $id = 'v1'): Intervention
    {
        $toMinutes = function (string $heure): int {
            [$h, $m] = array_map('intval', explode(':', $heure));

            return $h * 60 + $m;
        };

        return new Intervention($id, $date, $toMinutes($from), $toMinutes($to));
    }

    public function test_une_journee_ordinaire_ne_produit_que_des_heures_normales(): void
    {
        // Le 4 août 2026 est un mardi.
        $minutes = $this->minutes([$this->vacation('2026-08-04', '08:00', '16:00')]);

        $this->assertSame(['H_NORM' => 480], $minutes);
    }

    public function test_la_fenetre_de_nuit_coupe_la_vacation(): void
    {
        // 20:00 → 23:00 : une heure avant 21:00, deux après.
        $minutes = $this->minutes([$this->vacation('2026-08-04', '20:00', '23:00')]);

        $this->assertSame(60, $minutes['H_NORM']);
        $this->assertSame(120, $minutes['H_NUIT']);
    }

    public function test_les_minutes_d_apres_minuit_basculent_au_jour_suivant(): void
    {
        // 22:00 → 02:00 le dernier jour du mois : deux heures en août, deux en
        // septembre. Seules celles d'août sont attribuées à la période.
        $minutes = $this->minutes([$this->vacation('2026-08-31', '22:00', '02:00')]);

        $this->assertSame(120, $minutes['H_NUIT']);
        $this->assertArrayNotHasKey('H_NORM', $minutes);

        // La même vacation vue depuis septembre ne rend que l'autre moitié.
        $septembre = $this->minutes(
            [$this->vacation('2026-08-31', '22:00', '02:00')],
            ['target_month' => '2026-09'],
        );

        $this->assertSame(120, $septembre['H_NUIT']);
    }

    public function test_le_dimanche_prime_sur_la_nuit(): void
    {
        // Le 2 août 2026 est un dimanche : la nuit ne doit pas l'emporter.
        $minutes = $this->minutes([$this->vacation('2026-08-02', '20:00', '23:00')]);

        $this->assertSame(180, $minutes['H_DIM']);
        $this->assertArrayNotHasKey('H_NUIT', $minutes);
        $this->assertArrayNotHasKey('H_NORM', $minutes);
    }

    public function test_le_ferie_prime_sur_le_dimanche(): void
    {
        // Le 15 août 2026 est un samedi férié.
        $minutes = $this->minutes(
            [$this->vacation('2026-08-15', '08:00', '12:00')],
            ['holidays' => Holidays::forYears([2026])],
        );

        $this->assertSame(240, $minutes['H_FERIE']);
        $this->assertArrayNotHasKey('H_NORM', $minutes);
    }

    public function test_deux_vacations_qui_se_chevauchent_ne_comptent_qu_une_fois(): void
    {
        $minutes = $this->minutes([
            $this->vacation('2026-08-04', '08:00', '12:00', 'a'),
            $this->vacation('2026-08-04', '10:00', '14:00', 'b'),
        ]);

        // 08:00 → 14:00 sans double comptage des deux heures communes.
        $this->assertSame(360, $minutes['H_NORM']);
    }

    public function test_l_ecart_entre_deux_vacations_du_jour_compte_en_deplacement(): void
    {
        $minutes = $this->minutes([
            $this->vacation('2026-08-04', '08:00', '10:00', 'a'),
            $this->vacation('2026-08-04', '10:30', '12:00', 'b'),
        ]);

        $this->assertSame(210, $minutes['H_NORM']);
        $this->assertSame(30, $minutes['H_DEPLAC']);
    }

    public function test_une_coupure_trop_longue_n_est_pas_un_deplacement(): void
    {
        $minutes = $this->minutes([
            $this->vacation('2026-08-04', '08:00', '10:00', 'a'),
            $this->vacation('2026-08-04', '14:00', '16:00', 'b'),
        ]);

        $this->assertArrayNotHasKey('H_DEPLAC', $minutes);
    }

    public function test_arrivee_egale_depart_ne_vaut_rien(): void
    {
        $minutes = $this->minutes([$this->vacation('2026-08-04', '08:00', '08:00')]);

        $this->assertSame([], $minutes);
    }

    public function test_le_depassement_d_un_temps_plein_part_en_heures_supplementaires(): void
    {
        $minutes = $this->minutes(
            [$this->vacation('2026-08-04', '08:00', '18:00')],
            ['quota_minutes' => 480, 'quota_period' => 'mensuel', 'contract_type' => 'temps_plein'],
        );

        $this->assertSame(600, $minutes['H_NORM']);
        // Les heures supplémentaires qualifient le dépassement, elles ne
        // s'ajoutent pas aux minutes travaillées.
        $this->assertSame(120, $minutes['H_SUP']);
        $this->assertArrayNotHasKey('H_COMP', $minutes);
    }

    public function test_le_depassement_d_un_temps_partiel_part_en_heures_complementaires(): void
    {
        $minutes = $this->minutes(
            [$this->vacation('2026-08-04', '08:00', '18:00')],
            ['quota_minutes' => 480, 'quota_period' => 'mensuel', 'contract_type' => 'temps_partiel'],
        );

        $this->assertSame(120, $minutes['H_COMP']);
        $this->assertArrayNotHasKey('H_SUP', $minutes);
    }

    public function test_sans_quota_ni_type_de_contrat_le_depassement_est_signale_mais_pas_qualifie(): void
    {
        $result = $this->engine->allocate(
            [$this->vacation('2026-08-04', '08:00', '18:00')],
            ['target_month' => '2026-08'],
        );

        $codes = array_column($result['elements'], 'code');

        $this->assertNotContains('H_SUP', $codes);
        $this->assertNotContains('H_COMP', $codes);
        $this->assertTrue($result['meta']['flags']['quota_missing']);
        $this->assertTrue($result['meta']['flags']['contract_type_missing']);
        $this->assertSame(600, $result['meta']['worked_minutes']);
    }

    public function test_le_quota_hebdomadaire_se_rattache_au_mois_du_jeudi(): void
    {
        // Semaine du lundi 31 août au dimanche 6 septembre 2026 : son jeudi est
        // le 3 septembre, donc son dépassement appartient à septembre.
        $vacations = [
            $this->vacation('2026-08-31', '08:00', '18:00', 'a'),
            $this->vacation('2026-09-01', '08:00', '18:00', 'b'),
        ];
        $options = ['quota_minutes' => 600, 'quota_period' => 'hebdomadaire', 'contract_type' => 'temps_plein'];

        $aout = $this->engine->allocate($vacations, $options + ['target_month' => '2026-08']);
        $septembre = $this->engine->allocate($vacations, $options + ['target_month' => '2026-09']);

        // Le volume de la semaine est de 1200 minutes, soit 600 au-delà du quota.
        $this->assertSame(0, $aout['meta']['overage_minutes']);
        $this->assertSame(600, $septembre['meta']['overage_minutes']);
    }
}

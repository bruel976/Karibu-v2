<?php

namespace Tests\Unit\Pointages;

use App\Services\Pointages\AnomalyDetector;
use PHPUnit\Framework\TestCase;

/**
 * Règles de détection. Classe pure : chaque cas décrit une règle et rien
 * d'autre.
 */
class AnomalyDetectorTest extends TestCase
{
    private AnomalyDetector $detector;

    protected function setUp(): void
    {
        parent::setUp();

        $this->detector = new AnomalyDetector;
    }

    private function settings(array $overrides = []): array
    {
        return array_merge([
            'signature_required' => true,
            'geolocation_required' => true,
            'standard_start_time' => '08:00:00',
            'late_threshold_minutes' => 15,
        ], $overrides);
    }

    private function types(array $anomalies): array
    {
        return array_column($anomalies, 'type');
    }

    public function test_une_arrivee_conforme_ne_signale_rien(): void
    {
        $this->assertSame([], $this->detector->onArrival('08:10:00', 'data:image/png;base64,AA', 12.0, $this->settings()));
    }

    public function test_le_retard_se_mesure_au_dela_du_seuil(): void
    {
        // Pile sur le seuil : pas un retard.
        $this->assertSame([], $this->detector->onArrival('08:15:00', 'sig', 10.0, $this->settings()));

        $this->assertSame(
            [AnomalyDetector::LATE_ARRIVAL],
            $this->types($this->detector->onArrival('08:16:00', 'sig', 10.0, $this->settings())),
        );
    }

    public function test_le_seuil_de_retard_du_tenant_est_respecte(): void
    {
        $souple = $this->settings(['late_threshold_minutes' => 60]);

        $this->assertSame([], $this->detector->onArrival('08:45:00', 'sig', 10.0, $souple));
    }

    public function test_la_signature_n_est_exigee_que_si_le_tenant_le_demande(): void
    {
        $this->assertSame(
            [AnomalyDetector::MISSING_SIGNATURE],
            $this->types($this->detector->onArrival('08:00:00', null, 10.0, $this->settings())),
        );

        $this->assertSame(
            [],
            $this->detector->onArrival('08:00:00', null, 10.0, $this->settings(['signature_required' => false])),
        );
    }

    public function test_une_signature_vide_vaut_une_signature_manquante(): void
    {
        $this->assertSame(
            [AnomalyDetector::MISSING_SIGNATURE],
            $this->types($this->detector->onArrival('08:00:00', '', 10.0, $this->settings())),
        );
    }

    public function test_une_precision_gps_absente_ou_trop_large_est_signalee(): void
    {
        $absente = $this->detector->onArrival('08:00:00', 'sig', null, $this->settings());
        $this->assertSame([AnomalyDetector::IMPRECISE_GEOLOCATION], $this->types($absente));
        $this->assertStringContainsString('non transmise', $absente[0]['message']);

        $large = $this->detector->onArrival('08:00:00', 'sig', 250.0, $this->settings());
        $this->assertSame([AnomalyDetector::IMPRECISE_GEOLOCATION], $this->types($large));
        $this->assertStringContainsString('250', $large[0]['message']);

        // Pile sur le seuil : accepté.
        $this->assertSame([], $this->detector->onArrival('08:00:00', 'sig', 200.0, $this->settings()));
    }

    public function test_la_geolocalisation_non_exigee_ne_signale_rien(): void
    {
        $this->assertSame(
            [],
            $this->detector->onArrival('08:00:00', 'sig', null, $this->settings(['geolocation_required' => false])),
        );
    }

    public function test_plusieurs_regles_peuvent_se_cumuler(): void
    {
        $this->assertSame(
            [
                AnomalyDetector::LATE_ARRIVAL,
                AnomalyDetector::MISSING_SIGNATURE,
                AnomalyDetector::IMPRECISE_GEOLOCATION,
            ],
            $this->types($this->detector->onArrival('09:30:00', null, null, $this->settings())),
        );
    }

    public function test_une_mission_tres_courte_est_signalee(): void
    {
        $this->assertSame(
            [AnomalyDetector::ABNORMAL_DURATION],
            $this->types($this->detector->onDeparture(45, 'sig', 10.0, $this->settings())),
        );

        // Pile une heure : une visite normale.
        $this->assertSame([], $this->detector->onDeparture(60, 'sig', 10.0, $this->settings()));
    }

    public function test_une_duree_nulle_n_est_pas_une_mission_courte(): void
    {
        // Départ pointé dans la même minute que l'arrivée : ce n'est pas ce que
        // la règle de durée décrit.
        $this->assertSame([], $this->detector->onDeparture(0, 'sig', 10.0, $this->settings()));
    }

    public function test_le_depart_exige_sa_propre_signature(): void
    {
        $anomalies = $this->detector->onDeparture(120, null, 10.0, $this->settings());

        $this->assertSame([AnomalyDetector::MISSING_SIGNATURE], $this->types($anomalies));
        $this->assertStringContainsString('au départ', $anomalies[0]['message']);
    }

    public function test_le_seuil_de_duree_du_tenant_est_respecte(): void
    {
        // Un tenant peut décider qu'une visite de 45 minutes est normale.
        $souple = $this->settings(['min_duration_minutes' => 30, 'signature_required' => false, 'geolocation_required' => false]);

        $this->assertSame([], $this->detector->onDeparture(45, null, null, $souple));
        $this->assertSame(
            [AnomalyDetector::ABNORMAL_DURATION],
            $this->types($this->detector->onDeparture(20, null, null, $souple)),
        );
    }

    public function test_des_coordonnees_hors_du_territoire_sont_signalees(): void
    {
        $regles = $this->settings(['signature_required' => false, 'geolocation_required' => false]);

        // Le (0, 0) des capteurs défaillants comme un point loin de Mayotte.
        $this->assertSame(
            [AnomalyDetector::IMPLAUSIBLE_GEOLOCATION],
            $this->types($this->detector->onArrival('08:00:00', null, null, $regles, 0.0, 0.0)),
        );

        $this->assertSame(
            [AnomalyDetector::IMPLAUSIBLE_GEOLOCATION],
            $this->types($this->detector->onArrival('08:00:00', null, null, $regles, 48.8566, 2.3522)),
        );

        // Mamoudzou, précision imparfaite mais coordonnées recevables.
        $this->assertSame(
            [],
            $this->detector->onArrival('08:00:00', null, null, $regles, -12.7805, 45.2279),
        );

        // Sans coordonnées, la règle se tait.
        $this->assertSame([], $this->detector->onArrival('08:00:00', null, null, $regles));
    }
}

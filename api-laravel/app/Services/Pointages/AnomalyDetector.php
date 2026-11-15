<?php

namespace App\Services\Pointages;

/**
 * Détection des anomalies d'un pointage.
 *
 * Classe pure : elle reçoit les réglages du tenant et les données du pointage,
 * et rend la liste des anomalies. Aucun accès à la base, donc chaque règle se
 * vérifie cas par cas.
 *
 * Une anomalie ne REFUSE jamais un pointage. Un employé sur le terrain doit
 * pouvoir pointer même sans réseau fiable, sans GPS précis, ou avec un
 * bénéficiaire qui ne veut pas signer : refuser l'enregistrement ferait perdre
 * le fait, alors que le signaler laisse la hiérarchie trancher. C'est aussi la
 * raison pour laquelle « signature obligatoire » et « géolocalisation forcée »
 * sont ici des déclencheurs d'anomalie, et non des règles de validation.
 */
class AnomalyDetector
{
    public const LATE_ARRIVAL = 'late_arrival';

    public const MISSING_SIGNATURE = 'missing_signature';

    public const IMPRECISE_GEOLOCATION = 'imprecise_geolocation';

    public const IMPLAUSIBLE_GEOLOCATION = 'implausible_geolocation';

    public const ABNORMAL_DURATION = 'abnormal_duration';

    public const MISSING_DEPARTURE = 'missing_departure';

    public const OVERLAPPING_MISSION = 'overlapping_mission';

    public const CLOSED_PERIOD_MODIFICATION = 'closed_period_modification';

    /**
     * Au-delà de ce rayon, la position déclarée ne dit plus où l'employé se
     * trouvait : elle couvre un quartier entier.
     */
    private const GPS_THRESHOLD_METERS = 200;

    /** En dessous, la mission est trop courte pour être une visite. */
    private const MIN_DURATION_MINUTES = 60;

    /**
     * Le territoire desservi : la plateforme n'opère qu'à Mayotte. Des
     * coordonnées fournies mais hors de cette boîte — y compris le (0, 0) des
     * capteurs défaillants — ne prouvent rien sur la présence.
     */
    private const TERRITORY_BOUNDS = [
        'lat_min' => -13.05,
        'lat_max' => -12.60,
        'lng_min' => 44.95,
        'lng_max' => 45.35,
    ];

    /**
     * @param  array<string, mixed>  $settings  réglages du tenant
     * @return list<array{type: string, message: string}>
     */
    public function onArrival(
        ?string $arrivalTime,
        ?string $signature,
        ?float $gpsAccuracy,
        array $settings,
        ?float $lat = null,
        ?float $lng = null,
    ): array {
        $anomalies = [];

        $standardStart = (string) ($settings['standard_start_time'] ?? '08:00');
        $threshold = (int) ($settings['late_threshold_minutes'] ?? 15);

        if ($arrivalTime !== null && $this->isLate($arrivalTime, $standardStart, $threshold)) {
            $anomalies[] = [
                'type' => self::LATE_ARRIVAL,
                'message' => "Arrivée tardive (plus de {$threshold} min après ".mb_substr($standardStart, 0, 5).').',
            ];
        }

        if (($settings['signature_required'] ?? false) && ($signature === null || $signature === '')) {
            $anomalies[] = [
                'type' => self::MISSING_SIGNATURE,
                'message' => "Signature manquante à l'arrivée.",
            ];
        }

        if ($this->isImplausibleLocation($lat, $lng)) {
            $anomalies[] = [
                'type' => self::IMPLAUSIBLE_GEOLOCATION,
                'message' => 'Coordonnées GPS incohérentes avec le territoire de Mayotte.',
            ];
        }

        if ($geolocation = $this->geolocationAnomaly($gpsAccuracy, $settings)) {
            $anomalies[] = $geolocation;
        }

        return $anomalies;
    }

    /**
     * @param  array<string, mixed>  $settings
     * @return list<array{type: string, message: string}>
     */
    public function onDeparture(
        ?int $durationMinutes,
        ?string $signature,
        ?float $gpsAccuracy,
        array $settings,
        ?float $lat = null,
        ?float $lng = null,
    ): array {
        $anomalies = [];

        if (($settings['signature_required'] ?? false) && ($signature === null || $signature === '')) {
            $anomalies[] = [
                'type' => self::MISSING_SIGNATURE,
                'message' => 'Signature manquante au départ.',
            ];
        }

        if ($this->isImplausibleLocation($lat, $lng)) {
            $anomalies[] = [
                'type' => self::IMPLAUSIBLE_GEOLOCATION,
                'message' => 'Coordonnées GPS incohérentes avec le territoire de Mayotte.',
            ];
        }

        if ($geolocation = $this->geolocationAnomaly($gpsAccuracy, $settings)) {
            $anomalies[] = $geolocation;
        }

        // Une durée nulle n'est pas une mission courte : c'est un départ pointé
        // dans la même minute que l'arrivée, ce que la règle de durée ne décrit
        // pas. On ne signale que les visites réellement brèves.
        $minDuration = (int) ($settings['min_duration_minutes'] ?? self::MIN_DURATION_MINUTES);

        if ($durationMinutes !== null && $durationMinutes > 0 && $durationMinutes < $minDuration) {
            $anomalies[] = [
                'type' => self::ABNORMAL_DURATION,
                'message' => "Durée de mission très courte ({$durationMinutes} min).",
            ];
        }

        return $anomalies;
    }

    /**
     * @param  array<string, mixed>  $settings
     * @return array{type: string, message: string}|null
     */
    private function geolocationAnomaly(?float $gpsAccuracy, array $settings): ?array
    {
        if (! ($settings['geolocation_required'] ?? false)) {
            return null;
        }

        if ($gpsAccuracy === null) {
            return [
                'type' => self::IMPRECISE_GEOLOCATION,
                'message' => 'Précision GPS non transmise.',
            ];
        }

        if ($gpsAccuracy > self::GPS_THRESHOLD_METERS) {
            return [
                'type' => self::IMPRECISE_GEOLOCATION,
                'message' => 'Précision GPS insuffisante ('.round($gpsAccuracy).' m > '.self::GPS_THRESHOLD_METERS.' m).',
            ];
        }

        return null;
    }

    /**
     * Le retard se mesure sur l'heure déclarée, celle que l'employé et le
     * bénéficiaire ont vue, et non sur l'horodatage du serveur.
     */
    private function isLate(string $time, string $standardStart, int $thresholdMinutes): bool
    {
        return $this->minutesOfDay($time) > $this->minutesOfDay($standardStart) + $thresholdMinutes;
    }

    /**
     * Des coordonnées fournies mais impossibles pour le territoire : le (0, 0)
     * des capteurs défaillants comme les positions loin de Mayotte. Sans
     * coordonnées, la règle se tait — c'est la précision qui en parle alors.
     */
    private function isImplausibleLocation(?float $lat, ?float $lng): bool
    {
        if ($lat === null || $lng === null) {
            return false;
        }

        return $lat < self::TERRITORY_BOUNDS['lat_min']
            || $lat > self::TERRITORY_BOUNDS['lat_max']
            || $lng < self::TERRITORY_BOUNDS['lng_min']
            || $lng > self::TERRITORY_BOUNDS['lng_max'];
    }

    private function minutesOfDay(string $time): int
    {
        $parts = array_map('intval', explode(':', $time));

        return ($parts[0] ?? 0) * 60 + ($parts[1] ?? 0);
    }
}

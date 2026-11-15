<?php

namespace App\Services\Webhooks;

/**
 * =========================================================================
 * CONTRAT DE SIGNATURE — à remettre à l'intégrateur
 * =========================================================================
 *
 * Requête : POST <url de l'abonnement>
 *   Content-Type: application/json
 *   User-Agent: KaribuDagoni-Webhooks/1
 *   X-Karibu-Event:     <nom de l'évènement, ex. period.closed>
 *   X-Karibu-Delivery:  <identifiant de la livraison, stable entre tentatives>
 *   X-Karibu-Timestamp: <horodatage ISO 8601 de la création de la livraison>
 *   X-Karibu-Attempt:   <numéro de tentative, 1 pour la première>
 *   X-Karibu-Signature: sha256=<hex>
 *
 * La CHAÎNE SIGNÉE est le corps HTTP brut, octet pour octet, et rien d'autre :
 * ni horodatage concaténé, ni méthode, ni URL. Le corps est le JSON compact de
 * l'enveloppe :
 *
 *   {"event":"<event>","timestamp":"<iso>","data":{…}}
 *
 * Vérification côté récepteur (PHP) :
 *
 *   $attendu = 'sha256='.hash_hmac('sha256', $corpsBrut, $secret);
 *   hash_equals($attendu, $enTeteSignature);
 *
 * Le corps doit être lu BRUT : le ré-encoder après analyse change les octets et
 * invalide la signature. Une nouvelle tentative réémet exactement les mêmes
 * octets et la même signature ; seul X-Karibu-Attempt change.
 */
final class WebhookContract
{
    public const EVENT_HEADER = 'X-Karibu-Event';

    public const DELIVERY_HEADER = 'X-Karibu-Delivery';

    public const TIMESTAMP_HEADER = 'X-Karibu-Timestamp';

    public const ATTEMPT_HEADER = 'X-Karibu-Attempt';

    public const SIGNATURE_HEADER = 'X-Karibu-Signature';

    public const USER_AGENT = 'KaribuDagoni-Webhooks/1';

    /**
     * Évènements souscriptibles.
     *
     * Les noms sont anglicisés comme le reste de l'API ; la correspondance avec
     * ceux de l'implémentation Express (pointage.arrivee, facture.payee…) est
     * dans docs/renommage-schema-fr-en.json, à l'usage des intégrateurs
     * existants.
     */
    public const EVENTS = [
        'tenant.created',
        'tenant.updated',
        'tenant.cancelled',
        'pointage.arrival',
        'pointage.departure',
        'invoice.paid',
        'invoice.overdue',
        'employee.invited',
        'employee.deactivated',
        'period.closed',
        'export.ready',
    ];

    /** Nombre de tentatives au-delà duquel la livraison est abandonnée. */
    public const MAX_ATTEMPTS = 6;

    private const BACKOFF_BASE_SECONDS = 60;

    private const BACKOFF_CAP_SECONDS = 6 * 3600;

    public static function sign(string $body, string $secret): string
    {
        return 'sha256='.hash_hmac('sha256', $body, $secret);
    }

    /**
     * Délai avant la tentative suivante : base × 2^(n-1), plafonné.
     * Avec 60 s de base : 1 min, 2 min, 4 min, 8 min, 16 min, puis le plafond.
     */
    public static function backoffSeconds(int $attempts): int
    {
        $exponent = max(0, $attempts - 1);

        return (int) min(self::BACKOFF_BASE_SECONDS * 2 ** $exponent, self::BACKOFF_CAP_SECONDS);
    }
}

<?php

namespace App\Services\Platform;

use App\Exceptions\Domain\RuleViolation;
use App\Mail\TestEmail;
use App\Models\PlatformSetting;
use App\Models\User;
use App\Services\Auth\AuditLogger;

/**
 * Réglages de la plateforme : acheminement des codes OTP, compte d'envoi
 * e-mail, identifiants SMS et coordonnées publiées.
 *
 * Ces réglages ne sont pas mis en cache. La lecture porte sur une ligne unique
 * atteinte par sa clé primaire, ce qui ne justifie pas un cache ; et un cache
 * déposerait le mot de passe SMTP déchiffré dans un magasin qui, lui, n'est pas
 * chiffré — exactement ce que le chiffrement de la colonne évite.
 */
class PlatformSettingsService
{
    /** Valeur rendue à la place d'un secret. Jamais réécrite en base. */
    public const MASK = '••••••••';

    /**
     * Valeurs servies tant qu'aucun réglage n'a été enregistré. Elles
     * reprennent les défauts de la table : la première lecture précède la
     * première écriture.
     *
     * @var array<string, mixed>
     */
    private const DEFAULTS = [
        'otp_mode' => 'email',
        'smtp_host' => '',
        'smtp_port' => 587,
        'smtp_secure' => false,
        'smtp_user' => '',
        'smtp_password' => '',
        'smtp_from' => 'Karibu Dagoni <noreply@karibu-mayotte.fr>',
        'twilio_sid' => '',
        'twilio_auth_token' => '',
        'twilio_from' => '',
        'contact_email' => '',
        'contact_phone' => '',
        'contact_location' => '',
    ];

    /**
     * Champs dont une valeur vide n'a pas de sens : le défaut reprend la main.
     * Une adresse d'expéditeur vide ferait partir des messages sans émetteur.
     *
     * @var list<string>
     */
    private const NEVER_EMPTY = ['otp_mode', 'smtp_from'];

    /**
     * Seules colonnes qui acceptent NULL : les deux secrets, dont l'absence se
     * distingue de la chaîne vide. Partout ailleurs, le middleware du framework
     * transforme la chaîne vide envoyée par le backoffice en null, et il faut
     * lui rendre sa chaîne vide avant l'écriture.
     *
     * @var list<string>
     */
    private const NULLABLE_COLUMNS = ['smtp_password', 'twilio_auth_token'];

    /**
     * Correspondance entre la forme envoyée sur le fil — celle que rend
     * masked() — et les colonnes. La couche métier tient cette table parce
     * qu'elle tient les deux vocabulaires.
     *
     * @var array<string, array<string, string>|string>
     */
    private const WIRE_MAP = [
        'otp_mode' => 'otp_mode',
        'smtp' => [
            'host' => 'smtp_host',
            'port' => 'smtp_port',
            'secure' => 'smtp_secure',
            'user' => 'smtp_user',
            'password' => 'smtp_password',
            'from' => 'smtp_from',
        ],
        'twilio' => [
            'sid' => 'twilio_sid',
            'auth_token' => 'twilio_auth_token',
            'from' => 'twilio_from',
        ],
        'contact' => [
            'email' => 'contact_email',
            'phone' => 'contact_phone',
            'location' => 'contact_location',
        ],
    ];

    public function __construct(
        private readonly PlatformMailer $mailer,
        private readonly AuditLogger $audit,
    ) {}

    /**
     * Réglages effectifs, secrets en clair. Réservé aux appelants qui doivent
     * s'en servir pour émettre ; toute sortie d'API passe par masked() ou
     * publicSubset().
     *
     * @return array<string, mixed>
     */
    public function current(): array
    {
        $row = PlatformSetting::query()->find(PlatformSetting::KEY);

        if ($row === null) {
            return self::DEFAULTS;
        }

        $settings = self::DEFAULTS;

        foreach (array_keys(self::DEFAULTS) as $field) {
            $value = $row->getAttribute($field);

            if ($value === null) {
                continue;
            }

            if ($value === '' && in_array($field, self::NEVER_EMPTY, true)) {
                continue;
            }

            $settings[$field] = $value;
        }

        return $settings;
    }

    /**
     * Réglages destinés au backoffice : les secrets sont masqués et remplacés
     * par un indicateur disant si le canal est utilisable.
     *
     * @return array<string, mixed>
     */
    public function masked(): array
    {
        $settings = $this->current();

        return [
            'otp_mode' => $settings['otp_mode'],
            'smtp' => [
                'host' => $settings['smtp_host'],
                'port' => $settings['smtp_port'],
                'secure' => $settings['smtp_secure'],
                'user' => $settings['smtp_user'],
                'password' => $settings['smtp_password'] === '' ? '' : self::MASK,
                'from' => $settings['smtp_from'],
                'configured' => $settings['smtp_host'] !== '',
            ],
            'twilio' => [
                'sid' => $settings['twilio_sid'] === '' ? '' : mb_substr($settings['twilio_sid'], 0, 6).self::MASK,
                'auth_token' => $settings['twilio_auth_token'] === '' ? '' : self::MASK,
                'from' => $settings['twilio_from'],
                'configured' => $settings['twilio_sid'] !== ''
                    && $settings['twilio_auth_token'] !== ''
                    && $settings['twilio_from'] !== '',
            ],
            'contact' => $this->contact($settings),
        ];
    }

    /**
     * Sous-ensemble lisible sans authentification : le mode OTP, dont l'écran
     * de connexion a besoin pour savoir quoi demander, et les coordonnées, qui
     * sont écrites pour être publiées.
     *
     * N'ajouter ici que des champs destinés à des visiteurs anonymes.
     *
     * @return array<string, mixed>
     */
    public function publicSubset(): array
    {
        $settings = $this->current();

        return [
            'otp_mode' => $settings['otp_mode'],
            'contact' => $this->contact($settings),
        ];
    }

    /**
     * Écriture partielle : le backoffice n'envoie que ce qu'il modifie, et le
     * patch descend jusque dans les sous-objets.
     *
     * @param  array<string, mixed>  $patch  forme imbriquée, celle rendue par masked()
     * @return array<string, mixed>
     */
    public function update(array $patch, ?User $actor = null, ?string $ip = null): array
    {
        $changes = [];

        foreach (self::WIRE_MAP as $wireKey => $target) {
            if (! array_key_exists($wireKey, $patch)) {
                continue;
            }

            if (is_string($target)) {
                $changes[$target] = $patch[$wireKey];

                continue;
            }

            foreach ($target as $subKey => $column) {
                if (! is_array($patch[$wireKey]) || ! array_key_exists($subKey, $patch[$wireKey])) {
                    continue;
                }

                $value = $patch[$wireKey][$subKey];

                // Un secret renvoyé masqué est le secret déjà en base, que le
                // backoffice réaffiche tel qu'il l'a reçu. L'écrire détruirait
                // le mot de passe en le remplaçant par des puces.
                if ($this->isMasked($column, $value)) {
                    continue;
                }

                if ($value === null && ! in_array($column, self::NULLABLE_COLUMNS, true)) {
                    $value = '';
                }

                $changes[$column] = $value;
            }
        }

        if ($changes !== []) {
            PlatformSetting::query()->updateOrCreate(['key' => PlatformSetting::KEY], $changes);

            $this->audit->record('platform.settings.updated', $actor, $ip, 'platform_settings', PlatformSetting::KEY);
        }

        return $this->masked();
    }

    /**
     * Envoie un e-mail de vérification à l'adresse donnée.
     *
     * L'envoi est refusé si aucun compte d'envoi n'est joignable : le bouton
     * sert à constater qu'une configuration fonctionne, et répondre « envoyé »
     * quand le message est parti dans un fichier de log serait un mensonge.
     *
     * @return array<string, mixed>
     */
    public function sendTestEmail(string $to, ?User $actor = null, ?string $ip = null): array
    {
        $settings = $this->current();

        if (! $this->mailer->canSend($settings)) {
            throw new RuleViolation(
                'SMTP_NOT_CONFIGURED',
                "Aucun compte d'envoi n'est configuré : renseignez l'hôte SMTP avant de tester.",
            );
        }

        $sent = $this->mailer->send($to, new TestEmail((string) $settings['smtp_from']), $settings);

        $this->audit->record('platform.settings.test-email', $actor, $ip, 'platform_settings', PlatformSetting::KEY);

        return [
            'success' => true,
            'to' => $to,
            // Nul si le transport ne renvoie pas d'identifiant de message.
            'message_id' => $sent,
            'transport' => $this->mailer->transportName($settings),
        ];
    }

    /**
     * @param  array<string, mixed>  $settings
     * @return array<string, string>
     */
    private function contact(array $settings): array
    {
        return [
            'email' => (string) $settings['contact_email'],
            'phone' => (string) $settings['contact_phone'],
            'location' => (string) $settings['contact_location'],
        ];
    }

    private function isMasked(string $field, mixed $value): bool
    {
        if (! in_array($field, ['smtp_password', 'twilio_auth_token', 'twilio_sid'], true)) {
            return false;
        }

        return is_string($value) && str_contains($value, self::MASK);
    }
}

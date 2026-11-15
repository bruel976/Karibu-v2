<?php

namespace App\Services\Webhooks;

use App\Exceptions\Domain\WebhookTargetRefused;

/**
 * =========================================================================
 * GARDE-FOU SSRF (Server-Side Request Forgery)
 * =========================================================================
 *
 * LA MENACE
 * ---------
 * L'URL d'un webhook est saisie par un tenant_admin : c'est une entrée
 * utilisateur. Or c'est le SERVEUR qui l'appelle, depuis l'intérieur du réseau,
 * avec ses propres droits. Sans contrôle, l'API devient un relais vers tout ce
 * que le serveur joint et que le tenant ne joint pas :
 *
 *  - http://169.254.169.254/… : service de métadonnées du cloud, donc rôle IAM
 *    et jetons temporaires — une compromission complète de l'infrastructure ;
 *  - http://127.0.0.1:3306/, http://localhost:6379/ : bases et caches liés sur
 *    la boucle locale, et les points d'administration non authentifiés ;
 *  - http://10.0.0.5/, http://192.168.1.1/ : cartographie du réseau privé ;
 *  - un domaine PUBLIC qui RÉSOUT vers une adresse privée — contrôler la
 *    chaîne de l'URL ne voit rien ;
 *  - une redirection 302 vers l'une des cibles ci-dessus ;
 *  - un rebinding DNS : nom public à l'enregistrement, boucle locale à la
 *    livraison.
 *
 * LES CONTRE-MESURES
 * ------------------
 *  1. Schéma https imposé. En clair, la charge utile et sa signature circulent
 *     lisiblement et sont rejouables.
 *  2. Ni identifiants dans l'URL ni fragment : ce sont des vecteurs de
 *     divergence entre l'analyseur qui valide et le client qui appelle.
 *  3. Résolution DNS, puis refus de TOUTE adresse de boucle locale, privée,
 *     lien-local, CGNAT, multicast ou réservée, dans les deux familles. Une
 *     seule adresse interdite dans l'enregistrement suffit à refuser l'hôte :
 *     un enregistrement multi-adresses ne doit pas laisser le tirage au sort
 *     décider.
 *  4. Contrôle refait avant CHAQUE livraison, pas seulement à
 *     l'enregistrement. C'est la parade au rebinding.
 *  5. Aucune redirection suivie (withoutRedirecting côté client HTTP) : une
 *     redirection ne serait pas revalidée.
 *  6. Échec fermé : un nom qui ne résout pas est refusé, on ne tente pas « au
 *     cas où ».
 *
 * LA DÉROGATION DE DÉVELOPPEMENT
 * ------------------------------
 * Les tests visent un serveur local. Plutôt qu'un réglage désactivant la
 * protection — qu'un tenant pourrait un jour basculer — la seule dérogation
 * suit l'environnement de l'application :
 *
 *   - production               : garde-fou total, aucune dérogation ;
 *   - local, testing, staging  : cibles de boucle locale tolérées, et http
 *                                toléré seulement si la configuration le dit
 *                                (api.webhooks.allow_http).
 *
 * Elle est sûre parce qu'elle vient de la configuration du processus, jamais
 * d'une donnée de requête ni d'un réglage de tenant, et parce qu'elle se limite
 * à la machine locale : 169.254/16, 10/8, 172.16/12, 192.168/16, fc00::/7 et
 * fe80::/10 restent refusés même en développement. Le service de métadonnées du
 * cloud est donc inatteignable partout.
 */
class TargetGuard
{
    public const PUBLIC_ADDRESS = 'public';

    public const LOOPBACK = 'loopback';

    public const FORBIDDEN = 'forbidden';

    /**
     * Contrôle syntaxique seul, sans DNS. Utilisé à la validation d'un
     * abonnement, où la résolution d'un nom ferait dépendre un 422 d'un
     * résolveur.
     */
    public function assertUrlShape(string $raw): string
    {
        $url = trim($raw);
        $parts = parse_url($url);

        if ($parts === false || ! isset($parts['scheme'], $parts['host']) || $parts['host'] === '') {
            throw new WebhookTargetRefused('WEBHOOK_URL_INVALID', "L'URL de webhook est invalide.");
        }

        $scheme = mb_strtolower($parts['scheme']);

        if ($scheme !== 'https' && ! ($this->allowsPlainHttp() && $scheme === 'http')) {
            throw new WebhookTargetRefused(
                'WEBHOOK_URL_NOT_HTTPS',
                "L'URL de webhook doit utiliser le schéma https.",
            );
        }

        if (isset($parts['user']) || isset($parts['pass'])) {
            throw new WebhookTargetRefused(
                'WEBHOOK_URL_WITH_CREDENTIALS',
                "L'URL de webhook ne doit pas contenir d'identifiants.",
            );
        }

        if (isset($parts['fragment'])) {
            throw new WebhookTargetRefused(
                'WEBHOOK_URL_WITH_FRAGMENT',
                "L'URL de webhook ne doit pas contenir de fragment.",
            );
        }

        return $url;
    }

    /**
     * Contrôle complet : syntaxe, résolution DNS, classification des adresses.
     * Appelé à l'enregistrement ET juste avant chaque livraison.
     */
    public function assertSafe(string $raw): string
    {
        $url = $this->assertUrlShape($raw);
        $host = mb_strtolower(trim((string) parse_url($url, PHP_URL_HOST), '[]'));

        // Littéral d'adresse : pas de DNS, on classifie directement.
        if (filter_var($host, FILTER_VALIDATE_IP) !== false) {
            $this->assertAllowed($host, resolved: false);

            return $url;
        }

        // localhost ne passe pas toujours par le résolveur selon la machine :
        // il est classé explicitement.
        if ($host === 'localhost' || str_ends_with($host, '.localhost')) {
            if (! $this->allowsLoopback()) {
                throw new WebhookTargetRefused(
                    'WEBHOOK_URL_INTERNAL',
                    "L'URL de webhook cible une adresse interne, ce qui est refusé.",
                );
            }

            return $url;
        }

        $addresses = $this->resolve($host);

        if ($addresses === []) {
            throw new WebhookTargetRefused(
                'WEBHOOK_URL_UNRESOLVED',
                "Le nom d'hôte du webhook est introuvable.",
            );
        }

        foreach ($addresses as $address) {
            $this->assertAllowed($address, resolved: true);
        }

        return $url;
    }

    /**
     * Classe une adresse. Exposé pour que la classification se teste
     * directement, plage par plage.
     */
    public function classify(string $address): string
    {
        $bytes = @inet_pton($address);

        if ($bytes === false) {
            return self::FORBIDDEN;
        }

        return strlen($bytes) === 4
            ? $this->classifyIpv4($bytes)
            : $this->classifyIpv6($bytes);
    }

    /**
     * @return list<string>
     */
    private function resolve(string $host): array
    {
        $addresses = [];

        $v4 = @gethostbynamel($host);

        if (is_array($v4)) {
            $addresses = $v4;
        }

        // AAAA : une cible n'ayant qu'une adresse IPv6 doit être contrôlée, et
        // une adresse IPv6 interne ne doit pas passer parce que l'A est publique.
        $records = @dns_get_record($host, DNS_AAAA);

        if (is_array($records)) {
            foreach ($records as $record) {
                if (isset($record['ipv6'])) {
                    $addresses[] = (string) $record['ipv6'];
                }
            }
        }

        return array_values(array_unique($addresses));
    }

    private function assertAllowed(string $address, bool $resolved): void
    {
        $class = $this->classify($address);

        if ($class === self::PUBLIC_ADDRESS) {
            return;
        }

        if ($class === self::LOOPBACK && $this->allowsLoopback()) {
            return;
        }

        throw new WebhookTargetRefused(
            'WEBHOOK_URL_INTERNAL',
            $resolved
                ? "L'URL de webhook résout vers une adresse interne, ce qui est refusé."
                : "L'URL de webhook cible une adresse interne, ce qui est refusé.",
            ['address' => $address],
        );
    }

    private function classifyIpv4(string $bytes): string
    {
        [$a, $b, $c] = [ord($bytes[0]), ord($bytes[1]), ord($bytes[2])];

        return match (true) {
            $a === 127 => self::LOOPBACK,                     // 127.0.0.0/8
            $a === 0 => self::FORBIDDEN,                      // 0.0.0.0/8
            $a === 10 => self::FORBIDDEN,                     // privé
            $a === 172 && $b >= 16 && $b <= 31 => self::FORBIDDEN,
            $a === 192 && $b === 168 => self::FORBIDDEN,
            $a === 169 && $b === 254 => self::FORBIDDEN,      // métadonnées cloud
            $a === 100 && $b >= 64 && $b <= 127 => self::FORBIDDEN, // CGNAT
            $a === 192 && $b === 0 && $c === 0 => self::FORBIDDEN,
            $a === 192 && $b === 0 && $c === 2 => self::FORBIDDEN,
            $a === 198 && ($b === 18 || $b === 19) => self::FORBIDDEN,
            $a === 198 && $b === 51 && $c === 100 => self::FORBIDDEN,
            $a === 203 && $b === 0 && $c === 113 => self::FORBIDDEN,
            $a >= 224 => self::FORBIDDEN,                     // multicast, réservé, diffusion
            default => self::PUBLIC_ADDRESS,
        };
    }

    private function classifyIpv6(string $bytes): string
    {
        $b = array_map('ord', str_split($bytes));

        // ::ffff:a.b.c.d — sans ce cas, ::ffff:127.0.0.1 contournerait tout le
        // filtrage IPv4.
        if ($this->zeroes($b, 0, 10) && $b[10] === 0xFF && $b[11] === 0xFF) {
            return $this->classifyIpv4(substr($bytes, 12));
        }

        // 64:ff9b::/96 — NAT64 encapsule aussi une IPv4.
        if ($b[0] === 0x00 && $b[1] === 0x64 && $b[2] === 0xFF && $b[3] === 0x9B && $this->zeroes($b, 4, 12)) {
            return $this->classifyIpv4(substr($bytes, 12));
        }

        if ($this->zeroes($b, 0, 16)) {
            return self::FORBIDDEN; // :: non spécifiée
        }

        if ($this->zeroes($b, 0, 15) && $b[15] === 1) {
            return self::LOOPBACK; // ::1
        }

        return match (true) {
            ($b[0] & 0xFE) === 0xFC => self::FORBIDDEN,       // fc00::/7 locales uniques
            $b[0] === 0xFE && ($b[1] & 0xC0) === 0x80 => self::FORBIDDEN, // fe80::/10
            $b[0] === 0xFF => self::FORBIDDEN,                // ff00::/8 multicast
            $b[0] === 0x20 && $b[1] === 0x02 => self::FORBIDDEN, // 2002::/16 6to4
            $b[0] === 0x20 && $b[1] === 0x01 && $b[2] === 0x00 && $b[3] === 0x00 => self::FORBIDDEN, // Teredo
            default => self::PUBLIC_ADDRESS,
        };
    }

    /**
     * @param  array<int, int>  $bytes
     */
    private function zeroes(array $bytes, int $from, int $to): bool
    {
        for ($i = $from; $i < $to; $i++) {
            if ($bytes[$i] !== 0) {
                return false;
            }
        }

        return true;
    }

    /**
     * Le http en clair suppose DEUX conditions : ne pas être en production, et
     * que la configuration l'autorise explicitement. Le drapeau ne peut donc
     * que resserrer la règle — aucune valeur ne rend http acceptable en
     * production, ce qui serait le seul moyen de faire circuler une charge
     * utile signée en clair.
     */
    private function allowsPlainHttp(): bool
    {
        return ! app()->isProduction() && (bool) config('api.webhooks.allow_http');
    }

    private function allowsLoopback(): bool
    {
        return ! app()->isProduction();
    }
}

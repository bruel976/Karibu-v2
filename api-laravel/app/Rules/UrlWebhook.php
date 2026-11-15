<?php

namespace App\Rules;

use App\Exceptions\Domain\WebhookTargetRefused;
use App\Services\Webhooks\TargetGuard;
use Closure;
use Illuminate\Contracts\Validation\ValidationRule;

/**
 * URL d'un webhook de tenant, contrôlée à l'enregistrement.
 *
 * La classification des adresses n'est pas réimplémentée ici : elle appartient
 * à TargetGuard, qui est aussi ce que la livraison rejoue juste avant chaque
 * appel. Deux implémentations d'une même règle de sécurité finiraient par
 * diverger, et c'est la plus permissive qui ferait loi.
 *
 * La différence entre les deux moments est une différence de POLITIQUE, pas de
 * règle :
 *
 *  - à l'enregistrement, un nom qui ne résout pas est ACCEPTÉ. Un client peut
 *    déclarer l'URL d'un service pas encore publié, et faire dépendre un 422
 *    du résolveur du serveur rendrait l'API capricieuse. Le contrôle vise les
 *    cibles internes délibérées : celles-là résolvent.
 *  - avant chaque livraison, un nom qui ne résout pas est REFUSÉ, et le
 *    contrôle est refait intégralement. C'est là qu'est la sécurité, et c'est
 *    le seul endroit où elle puisse être : un nom peut changer d'adresse entre
 *    l'enregistrement et l'appel.
 */
class UrlWebhook implements ValidationRule
{
    public function __construct(private readonly TargetGuard $guard = new TargetGuard) {}

    public function validate(string $attribute, mixed $value, Closure $fail): void
    {
        if (! is_string($value)) {
            $fail('Cette URL est invalide.');

            return;
        }

        try {
            $this->guard->assertUrlShape($value);
        } catch (WebhookTargetRefused $refused) {
            $fail($refused->getMessage());

            return;
        }

        $host = mb_strtolower(trim((string) parse_url($value, PHP_URL_HOST), '[]'));

        if ($host === 'localhost' || str_ends_with($host, '.localhost')) {
            $fail('Un webhook ne peut pas viser la machine locale.');

            return;
        }

        foreach ($this->addresses($host) as $address) {
            if ($this->guard->classify($address) !== TargetGuard::PUBLIC_ADDRESS) {
                $fail('Un webhook ne peut pas viser une adresse privée ou réservée.');

                return;
            }
        }
    }

    /**
     * Adresses derrière l'hôte : celle que porte l'URL si c'est un littéral,
     * sinon celles que renvoie le DNS, IPv4 et IPv6. Une résolution qui
     * n'aboutit pas ne rend rien — voir la politique décrite plus haut.
     *
     * @return list<string>
     */
    private function addresses(string $host): array
    {
        if (filter_var($host, FILTER_VALIDATE_IP) !== false) {
            return [$host];
        }

        $records = @dns_get_record($host, DNS_A | DNS_AAAA);

        if ($records === false) {
            return [];
        }

        return array_values(array_filter(array_map(
            fn (array $line) => $line['ip'] ?? $line['ipv6'] ?? null,
            $records,
        )));
    }
}

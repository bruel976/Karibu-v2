<?php

namespace App\Rules;

use App\Models\Role;
use Closure;
use Illuminate\Validation\Rules\Password;

/**
 * Politique de mot de passe, indexée sur le rôle du compte concerné.
 *
 * Point unique : les trois endroits où un mot de passe est posé — changement
 * par l'utilisateur, création d'un compte par un tenant_admin, finalisation
 * d'une invitation — passent tous par ici. Les valeurs sont dans config/api.php.
 */
class PasswordPolicy
{
    /**
     * Rôles à qui la vérification des fuites connues est demandée.
     */
    private const ADMIN_ROLES = [Role::SUPER_ADMIN, Role::TENANT_ADMIN];

    /**
     * Règles de validation d'un mot de passe pour ce rôle.
     *
     * @return list<mixed>
     */
    public static function rules(?string $role, bool $required = true): array
    {
        return [
            $required ? 'required' : 'nullable',
            'string',
            self::limiteEnOctets(),
            self::contrainte($role),
        ];
    }

    /**
     * Longueur minimale exigée d'un rôle. Un rôle inconnu — le champ n'a pas
     * encore été validé quand la règle est construite — se voit appliquer le
     * seuil le plus haut.
     */
    public static function minimumLength(?string $role): int
    {
        $thresholds = (array) config('api.mot_de_passe.longueur_min');

        return (int) ($thresholds[(string) $role] ?? max($thresholds));
    }

    private static function contrainte(?string $role): Password
    {
        $rule = Password::min(self::minimumLength($role));

        if (config('api.mot_de_passe.verifier_compromission')
            && in_array((string) $role, self::ADMIN_ROLES, true)) {
            $rule = $rule->uncompromised();
        }

        return $rule;
    }

    /**
     * bcrypt ne lit que les 72 premiers octets et tronque le reste sans le dire.
     * Un max: de validation compterait des caractères, pas des octets : une
     * phrase de passe accentuée passerait le contrôle tout en étant tronquée.
     */
    private static function limiteEnOctets(): Closure
    {
        return function (string $attribute, mixed $value, Closure $failure): void {
            $bytes = (int) config('api.mot_de_passe.octets_max');

            if (is_string($value) && strlen($value) > $bytes) {
                $failure("Le mot de passe ne doit pas dépasser {$bytes} octets.");
            }
        };
    }
}

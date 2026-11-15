<?php

namespace App\Services\Auth;

use App\Models\Invitation;
use App\Models\Tenant;
use App\Models\User;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;

/**
 * Accès aux comptes pour les parcours d'authentification.
 *
 * Les contrôleurs d'authentification orchestrent la séquence de contrôles et en
 * forment les réponses ; toute lecture et toute écriture en base passent ici.
 */
class AccountService
{
    /**
     * Compte désigné par son adresse e-mail.
     */
    public function byEmail(string $email): ?User
    {
        return User::query()->where('email', trim($email))->first();
    }

    /**
     * Compte désigné par son numéro de téléphone.
     */
    public function byPhone(string $phone): ?User
    {
        return User::query()->where('phone', $phone)->first();
    }

    /**
     * Compte désigné indifféremment par son adresse ou par son numéro : les deux
     * sont uniques.
     */
    public function byIdentifier(string $identifier): ?User
    {
        $identifier = trim($identifier);

        if ($identifier === '') {
            return null;
        }

        return User::query()
            ->where(fn ($q) => $q->where('phone', $identifier)->orWhere('email', $identifier))
            ->first();
    }

    public function passwordMatches(User $user, string $password): bool
    {
        if ($user->password_hash === null) {
            return false;
        }

        return Hash::check($password, (string) $user->password_hash);
    }

    /**
     * Consomme un temps de calcul comparable à une vérification réelle.
     *
     * Sans cela, une réponse plus rapide sur un numéro inconnu révélerait par sa
     * durée quels comptes existent.
     */
    public function consumeVerificationTime(string $password): void
    {
        Hash::make($password);
    }

    public function recordLogin(User $user): void
    {
        $user->forceFill(['last_login_at' => now()])->save();
    }

    public function changePassword(User $user, string $newPassword): void
    {
        $user->forceFill([
            'password_hash' => $newPassword,
            'password_reset_required' => false,
        ])->save();
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function updateProfile(User $user, array $data): User
    {
        $user->update($data);

        return $user->refresh();
    }

    public function tenantOf(User $user): ?Tenant
    {
        return $user->tenant_id === null ? null : $user->tenant()->first();
    }

    /**
     * Invitation encore valide correspondant à ce code, s'il y en a une.
     */
    public function validInvitation(User $user, string $code): ?Invitation
    {
        return Invitation::query()
            ->where('user_id', $user->getKey())
            ->where('invitation_code_hash', hash('sha256', $code))
            ->valid()
            ->first();
    }

    /**
     * Pose le mot de passe, active le compte et consomme ses invitations.
     */
    public function completeInvitation(User $user, string $password): User
    {
        DB::transaction(function () use ($user, $password): void {
            $user->forceFill([
                'password_hash' => $password,
                'password_reset_required' => false,
                'status' => 'active',
            ])->save();

            // Toutes les invitations du compte sont consommées.
            Invitation::query()->where('user_id', $user->getKey())->delete();
        });

        return $user->refresh();
    }
}

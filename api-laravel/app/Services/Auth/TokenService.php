<?php

namespace App\Services\Auth;

use App\Models\User;
use App\Models\UserRefreshToken;
use Firebase\JWT\JWT;
use Firebase\JWT\Key;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use stdClass;
use Throwable;

/**
 * Émission et vérification des jetons.
 *
 * Une seule forme de jeton d'accès pour les deux parcours de connexion, mot de
 * passe comme OTP : un JWT HS256 non stocké, court, portant le rôle et le tenant.
 * Le jeton de rafraîchissement est une chaîne opaque, stockée hachée en SHA-256
 * dans user_refresh_tokens, et remplacée à chaque utilisation.
 */
class TokenService
{
    public const TYPE_ACCESS = 'access';

    /**
     * Émet un couple de jetons pour un appareil.
     *
     * @return array{access_token: string, token_type: string, expires_in: int, refresh_token: string, refresh_expires_at: string}
     */
    public function issue(User $user, ?string $deviceId = null, ?string $userAgent = null): array
    {
        $issuedAt = now();
        $expiresAt = $issuedAt->copy()->addMinutes($this->accessTtl());

        $jwt = JWT::encode([
            'iss' => (string) config('jwt.issuer'),
            'sub' => (string) $user->getKey(),
            'typ' => self::TYPE_ACCESS,
            'jti' => (string) Str::uuid(),
            'iat' => $issuedAt->getTimestamp(),
            'exp' => $expiresAt->getTimestamp(),
            'role' => (string) $user->role,
            'tenant_id' => $user->tenant_id,
        ], $this->key(), $this->algo());

        $refresh = $this->createRefreshToken($user, $deviceId, $userAgent);

        return [
            'access_token' => $jwt,
            'token_type' => 'Bearer',
            'expires_in' => $this->accessTtl() * 60,
            'refresh_token' => $refresh['token'],
            'refresh_expires_at' => $refresh['expires_at'],
        ];
    }

    /**
     * Jeton d'usurpation : court, non renouvelable, et portant l'identité réelle
     * de l'opérateur dans la revendication act.
     *
     * Pas de jeton de rafraîchissement : une session d'usurpation ne se prolonge
     * pas, elle se redemande.
     *
     * @return array{access_token: string, token_type: string, expires_in: int, impersonated_by: string}
     */
    public function issueImpersonation(User $target, User $actor): array
    {
        $issuedAt = now();
        $ttl = max(1, (int) config('jwt.impersonation_ttl_minutes'));
        $expiresAt = $issuedAt->copy()->addMinutes($ttl);

        $jwt = JWT::encode([
            'iss' => (string) config('jwt.issuer'),
            'sub' => (string) $target->getKey(),
            'typ' => self::TYPE_ACCESS,
            'jti' => (string) Str::uuid(),
            'iat' => $issuedAt->getTimestamp(),
            'exp' => $expiresAt->getTimestamp(),
            'role' => (string) $target->role,
            'tenant_id' => $target->tenant_id,
            // Qui agit réellement derrière ce jeton.
            'act' => (string) $actor->getKey(),
        ], $this->key(), $this->algo());

        return [
            'access_token' => $jwt,
            'token_type' => 'Bearer',
            'expires_in' => $ttl * 60,
            'impersonated_by' => (string) $actor->getKey(),
        ];
    }

    /**
     * Décode un jeton d'accès. Renvoie null s'il est invalide, expiré, ou s'il ne
     * s'agit pas d'un jeton d'accès.
     */
    public function decode(string $jwt): ?stdClass
    {
        try {
            $payload = JWT::decode($jwt, new Key($this->key(), $this->algo()));
        } catch (Throwable) {
            return null;
        }

        if (($payload->typ ?? null) !== self::TYPE_ACCESS) {
            return null;
        }

        return $payload;
    }

    /**
     * Utilisateur porté par un jeton d'accès, s'il est encore actif.
     */
    public function userFromToken(string $jwt): ?User
    {
        $payload = $this->decode($jwt);

        if ($payload === null || ! isset($payload->sub)) {
            return null;
        }

        $user = User::query()->find((string) $payload->sub);

        if ($user === null || $user->status !== 'active') {
            return null;
        }

        return $user;
    }

    /**
     * Échange un jeton de rafraîchissement contre un nouveau couple, en révoquant
     * l'ancien. Renvoie null si le jeton est inconnu, expiré ou révoqué.
     *
     * @return array{access_token: string, token_type: string, expires_in: int, refresh_token: string, refresh_expires_at: string}|null
     */
    public function refresh(string $refreshToken, ?string $deviceId = null, ?string $userAgent = null): ?array
    {
        $line = UserRefreshToken::query()
            ->where('token_hash', $this->hash($refreshToken))
            ->first();

        if ($line === null) {
            return null;
        }

        // Un jeton expiré est purgé au passage.
        if ($line->expires_at !== null && $line->expires_at->isPast()) {
            $line->delete();

            return null;
        }

        $user = User::query()->find($line->user_id);

        if ($user === null || $user->status !== 'active') {
            $line->delete();

            return null;
        }

        return DB::transaction(function () use ($line, $user, $deviceId, $userAgent) {
            // Rotation : l'ancien jeton ne peut plus servir.
            $line->delete();

            return $this->issue($user, $deviceId ?? $line->device_id, $userAgent ?? $line->user_agent);
        });
    }

    /**
     * Révoque un jeton de rafraîchissement précis.
     */
    public function revoke(string $refreshToken): bool
    {
        return UserRefreshToken::query()
            ->where('token_hash', $this->hash($refreshToken))
            ->delete() > 0;
    }

    /**
     * Révoque toutes les sessions d'un utilisateur.
     */
    public function revokeAll(User $user): int
    {
        return UserRefreshToken::query()->where('user_id', $user->getKey())->delete();
    }

    /**
     * @return array{token: string, expires_at: string}
     */
    private function createRefreshToken(User $user, ?string $deviceId, ?string $userAgent): array
    {
        $token = Str::random(64);
        $expiresAt = now()->addDays((int) config('jwt.refresh_ttl_jours'));

        // Un appareil ne conserve qu'une session : le renouvellement remplace la précédente.
        if ($deviceId !== null && $deviceId !== '') {
            UserRefreshToken::query()
                ->where('user_id', $user->getKey())
                ->where('device_id', $deviceId)
                ->delete();
        }

        UserRefreshToken::create([
            'user_id' => $user->getKey(),
            'token_hash' => $this->hash($token),
            'device_id' => $deviceId,
            'user_agent' => $userAgent === null ? null : Str::limit($userAgent, 490, ''),
            'expires_at' => $expiresAt,
        ]);

        return ['token' => $token, 'expires_at' => $expiresAt->toIso8601String()];
    }

    private function hash(string $token): string
    {
        return hash('sha256', $token);
    }

    private function accessTtl(): int
    {
        return max(1, (int) config('jwt.access_ttl_minutes'));
    }

    private function algo(): string
    {
        return (string) config('jwt.algo');
    }

    /**
     * Clé de signature. APP_KEY est stockée en base64 par Laravel : on la décode
     * pour signer avec les 256 bits d'entropie réels.
     */
    private function key(): string
    {
        $secret = (string) config('jwt.secret');

        if ($secret === '') {
            throw new \RuntimeException('JWT_SECRET ou APP_KEY doit être défini pour signer les jetons.');
        }

        if (str_starts_with($secret, 'base64:')) {
            $decode = base64_decode(substr($secret, 7), true);

            if ($decode !== false) {
                return $decode;
            }
        }

        return $secret;
    }
}

<?php

namespace App\Services\Platform;

use App\Exceptions\Domain\Conflict;
use App\Exceptions\Domain\NotFound;
use App\Models\AuditLog;
use App\Models\GdprRequest;
use App\Models\PointageSession;
use App\Models\User;
use App\Services\Auth\AuditLogger;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;

/**
 * Exécution des demandes RGPD.
 *
 * Deux droits, deux traitements :
 *
 *  - EXPORT (droit d'accès) : un fichier JSON rassemblant ce que l'API détient
 *    sur la personne. Il est écrit sur un disque privé et ne se télécharge que
 *    par une route authentifiée : un export RGPD est le dossier personnel le
 *    plus complet que le système sache produire, il ne se dépose pas derrière
 *    une URL devinable.
 *
 *  - SUPPRESSION (droit à l'effacement) : anonymisation, pas suppression de
 *    ligne. Un employé qui part laisse derrière lui des pointages signés par
 *    des bénéficiaires et des lignes de paie : ce sont les pièces d'une
 *    activité déclarée, que l'employeur doit conserver. Effacer la ligne du
 *    compte ferait disparaître avec elle des faits qui ne lui appartiennent pas
 *    seuls — et les clés étrangères RESTRICT s'y opposent de toute façon. On
 *    retire donc l'identité et on garde les faits.
 */
class GdprExecutor
{
    /** Valeur inscrite en place d'une donnée identifiante. */
    public const REDACTED = 'ANONYMISE';

    public function __construct(private readonly AuditLogger $audit) {}

    /**
     * Traite une demande de bout en bout. Appelée par la file.
     */
    public function process(string $requestId): void
    {
        $request = GdprRequest::query()->find($requestId);

        if ($request === null || $request->status === 'processed') {
            return;
        }

        $user = User::query()->find($request->user_id);

        if ($user === null) {
            $request->update([
                'status' => 'rejected',
                'processed_at' => now(),
            ]);

            return;
        }

        $request->update(['status' => 'in_progress']);

        $resultUrl = $request->type === 'export'
            ? $this->export($request, $user)
            : $this->anonymize($request, $user);

        $request->update([
            'status' => 'processed',
            'processed_at' => now(),
            'result_url' => $resultUrl,
        ]);
    }

    /**
     * Fichier de l'export d'une demande traitée.
     *
     * @return array{filename: string, mime_type: string, bytes: string}
     */
    public function file(GdprRequest $request): array
    {
        if ($request->type !== 'export') {
            throw new Conflict(
                'NOT_AN_EXPORT',
                'Cette demande est une suppression : elle ne produit pas de fichier.',
            );
        }

        if ($request->status !== 'processed' || $request->result_url === null) {
            throw new Conflict(
                'REQUEST_NOT_PROCESSED',
                "Cette demande n'est pas encore traitée.",
                ['status' => $request->status],
            );
        }

        $disk = Storage::disk((string) config('gdpr.disk'));

        if (! $disk->exists((string) $request->result_url)) {
            throw new NotFound('EXPORT_FILE_MISSING', "Le fichier de cet export n'est plus disponible.");
        }

        return [
            'filename' => 'export-rgpd-'.$request->getKey().'.json',
            'mime_type' => 'application/json',
            'bytes' => (string) $disk->get((string) $request->result_url),
        ];
    }

    /**
     * Rassemble et écrit les données de la personne.
     *
     * @return string chemin du fichier produit, tel que le porte result_url
     */
    private function export(GdprRequest $request, User $user): string
    {
        $payload = [
            'exported_at' => now()->toIso8601String(),
            'request_id' => $request->getKey(),
            'account' => $this->account($user),
            'consent' => $user->gdprConsent?->toArray(),
            'sessions' => $this->sessions($user),
            'pointages' => $this->pointages($user),
            'payroll_lines' => $this->payrollLines($user),
            'audit_trail' => $this->auditTrail($user),
        ];

        $path = sprintf(
            '%s/%s/%s.json',
            trim((string) config('gdpr.path'), '/'),
            $user->getKey(),
            $request->getKey(),
        );

        Storage::disk((string) config('gdpr.disk'))->put(
            $path,
            (string) json_encode($payload, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES),
        );

        $this->audit->record('gdpr.exported', null, null, 'users', (string) $user->getKey());

        return $path;
    }

    /**
     * Retire l'identité et coupe tous les accès, en gardant les faits.
     */
    private function anonymize(GdprRequest $request, User $user): ?string
    {
        $this->anonymizeUser($user);

        $this->audit->record('gdpr.anonymized', null, null, 'users', (string) $user->getKey());

        return null;
    }

    /**
     * Anonymisation d'un compte, réutilisable hors d'une demande RGPD
     * (purge d'un tenant entier, par exemple). Retire l'identité, coupe les
     * accès — jetons, invitations, signature numérisée — et recolle le nom
     * anonymisé dans les pointages, qui restent comme pièces d'une activité
     * déclarée.
     */
    public function anonymizeUser(User $user): void
    {
        DB::transaction(function () use ($user) {
            // Le téléphone et l'adresse sont uniques : leur valeur anonyme doit
            // rester unique elle aussi, sinon anonymiser un second compte
            // échouerait sur la contrainte. Le marqueur est donc dérivé de
            // l'identifiant du compte, dont on écarte la tête : un UUID v7
            // commence par un horodatage, et deux comptes créés dans la même
            // milliseconde partagent leurs premiers caractères.
            //
            // Il est aussi déterministe : réanonymiser le même compte réécrit
            // les mêmes valeurs, donc ne se heurte pas à lui-même.
            $hex = str_replace('-', '', (string) $user->getKey());
            $marker = mb_substr($hex, -29);

            $user->forceFill([
                'last_name' => self::REDACTED,
                'first_name' => self::REDACTED,
                // 30 caractères, la largeur exacte de la colonne.
                'phone' => '0'.$marker,
                'email' => 'anonymise+'.$hex.'@invalid.local',
                'digitised_signature' => null,
                'fcm_token' => null,
                'password_hash' => null,
                'password_reset_required' => false,
                'status' => 'inactive',
            ])->save();

            // Les jetons de session et les invitations ouvrent un accès : ils
            // partent, sans quoi l'anonymisation laisserait une porte.
            $user->refreshTokens()->delete();
            $user->invitations()->delete();

            $user->gdprConsent?->update(['accepted' => false, 'revoked_at' => now()]);

            // Le nom recopié dans les pointages est une donnée identifiante ;
            // le pointage lui-même reste, il porte la signature d'un tiers.
            PointageSession::query()
                ->allTenants()
                ->where('employee_id', $user->getKey())
                ->update([
                    'employee_name' => self::REDACTED,
                    'arrival_employee_signature' => null,
                    'departure_employee_signature' => null,
                ]);
        });
    }

    /**
     * @return array<string, mixed>
     */
    private function account(User $user): array
    {
        // Le hash du mot de passe n'est pas une donnée que la personne a le
        // droit de récupérer : c'est un secret d'authentification, et le lui
        // remettre n'ajoute rien à sa connaissance de ses données.
        return $user->makeHidden(['password_hash'])->toArray();
    }

    /**
     * @return list<array<string, mixed>>
     */
    private function sessions(User $user): array
    {
        // Les jetons eux-mêmes sont hachés et n'ont aucun intérêt ici : ce qui
        // renseigne la personne, c'est quand et depuis quel appareil.
        return $user->refreshTokens()
            ->get(['device_id', 'user_agent', 'created_at', 'expires_at'])
            ->map(fn ($token) => $token->toArray())
            ->all();
    }

    /**
     * @return list<array<string, mixed>>
     */
    private function pointages(User $user): array
    {
        return PointageSession::query()
            ->allTenants()
            ->where('employee_id', $user->getKey())
            ->orderBy('date')
            ->get([
                'id', 'date', 'location', 'arrival_time', 'departure_time',
                'duration_minutes', 'status', 'arrival_address', 'departure_address',
            ])
            ->map(fn (PointageSession $session) => $session->toArray())
            ->all();
    }

    /**
     * @return list<array<string, mixed>>
     */
    private function payrollLines(User $user): array
    {
        return DB::table('payroll_lines')
            ->where('employee_id', $user->getKey())
            ->orderBy('period')
            ->get(['period', 'canonical_code', 'quantity_minutes', 'unit', 'payroll_number', 'establishment'])
            ->map(fn ($line) => (array) $line)
            ->all();
    }

    /**
     * @return list<array<string, mixed>>
     */
    private function auditTrail(User $user): array
    {
        // audit_logs ne porte pas le trait de cloisonnement : le filtre est
        // écrit, et il est ici plus étroit que le tenant — l'acteur lui-même.
        return AuditLog::query()
            ->where('actor_id', $user->getKey())
            ->orderByDesc('created_at')
            ->limit((int) config('gdpr.audit_limit'))
            ->get(['action', 'target_type', 'target_id', 'ip', 'created_at'])
            ->map(fn (AuditLog $log) => $log->toArray())
            ->all();
    }
}

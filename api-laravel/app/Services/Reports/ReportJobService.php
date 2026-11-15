<?php

namespace App\Services\Reports;

use App\Exceptions\Domain\Conflict;
use App\Exceptions\Domain\NotFound;
use App\Exceptions\Domain\RuleViolation;
use App\Jobs\GenerateReportJob;
use App\Models\ReportJob;
use App\Models\Tenant;
use App\Models\User;
use App\Support\Context;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Storage;
use Throwable;

/**
 * Demandes de rapport : mise en file, avancement, téléchargement, et le
 * rapport mensuel rendu sur-le-champ.
 *
 * Deux chemins coexistent, comme dans l'API Express. Le rapport mensuel est
 * court et attendu tout de suite : il est rendu dans la requête. Un rapport sur
 * plage libre peut couvrir une année et plusieurs centaines de pointages, avec
 * leurs signatures : il passe par la file, et le client suit son avancement.
 */
class ReportJobService
{
    public function __construct(
        private readonly ReportContentService $content,
        private readonly ReportRenderer $renderer,
    ) {}

    /**
     * Met une demande en file et rend de quoi la suivre.
     *
     * @param  array<string, mixed>  $input
     * @return array<string, mixed>
     */
    public function enqueue(Context $context, array $input): array
    {
        $tenantId = $context->tenantForWrite();

        [$start, $end] = $this->boundedPeriod((string) $input['start_date'], (string) $input['end_date']);

        $job = ReportJob::create([
            'tenant_id' => $tenantId,
            'requested_by' => $context->actor->getKey(),
            'type' => $input['type'] ?? 'custom',
            'start_date' => $start,
            'end_date' => $end,
            'employee_ids' => $this->employeeIds($tenantId, $input['employee_ids'] ?? []),
            'format' => $input['format'] ?? 'pdf',
            'options' => $input['options'] ?? [],
            'status' => ReportJob::STATUS_PENDING,
            'progress' => 0,
        ]);

        GenerateReportJob::dispatch((string) $job->getKey());

        return [
            'job_id' => $job->getKey(),
            'status' => $job->status,
            'estimated_seconds' => (int) config('reports.estimated_seconds'),
        ];
    }

    /**
     * @return array<string, mixed>
     */
    public function status(Context $context, string $jobId): array
    {
        $job = $this->find($context, $jobId);

        return [
            'job_id' => $job->getKey(),
            'status' => $job->status,
            'progress' => $job->progress,
            'error' => $job->error,
            'result' => $job->isReady() && ! $job->hasExpired()
                ? [
                    'format' => $job->format,
                    'size_bytes' => $job->size_bytes,
                    'expires_at' => $job->expires_at?->toIso8601String(),
                ]
                : null,
        ];
    }

    /**
     * Fichier d'un rapport terminé.
     *
     * @return array{filename: string, mime_type: string, bytes: string}
     */
    public function download(Context $context, string $jobId): array
    {
        $job = $this->find($context, $jobId);

        if (! $job->isReady()) {
            throw new Conflict(
                'JOB_NOT_READY',
                match ($job->status) {
                    ReportJob::STATUS_FAILED => 'La génération a échoué : relancez la demande.',
                    default => "Le rapport n'est pas encore prêt.",
                },
                ['status' => $job->status, 'progress' => $job->progress],
            );
        }

        if ($job->hasExpired()) {
            throw new NotFound('JOB_EXPIRED', 'Ce rapport a expiré : relancez la demande.');
        }

        $disk = Storage::disk((string) config('reports.disk'));

        if (! $disk->exists((string) $job->file_path)) {
            // La ligne dit « terminé » mais le fichier a disparu : le dire
            // franchement vaut mieux que rendre un document vide.
            throw new NotFound('REPORT_FILE_MISSING', "Le fichier du rapport n'est plus disponible.");
        }

        return [
            'filename' => $this->filename($job),
            'mime_type' => $this->renderer->mimeType((string) $job->format),
            'bytes' => (string) $disk->get((string) $job->file_path),
        ];
    }

    /**
     * Rapport mensuel, rendu dans la requête.
     *
     * @return array{filename: string, mime_type: string, bytes: string}
     */
    public function monthly(Context $context, string $month, ?string $employeeId = null): array
    {
        $tenant = $this->tenant($context->tenantForWrite());

        $start = Carbon::createFromFormat('Y-m-d', $month.'-01')->startOfMonth();
        $end = $start->copy()->endOfMonth();

        $employees = $employeeId !== null && $employeeId !== 'all' ? [$employeeId] : [];

        $content = $this->content->build(
            $tenant,
            $start->toDateString(),
            $end->toDateString(),
            $employees,
            ['include_signatures' => true, 'include_statistics' => true],
        );

        return [
            'filename' => 'rapport-'.$month.'-'.($tenant->code ?? $tenant->getKey()).'.pdf',
            'mime_type' => $this->renderer->mimeType('pdf'),
            'bytes' => $this->renderer->render($content, 'pdf'),
        ];
    }

    /**
     * Exécution d'une demande. Appelée par la file, donc sans utilisateur
     * authentifié : le tenant vient de la ligne, pas d'un contexte.
     */
    public function run(string $jobId): void
    {
        $job = ReportJob::query()->allTenants()->find($jobId);

        if ($job === null) {
            return;
        }

        $job->update(['status' => ReportJob::STATUS_RUNNING, 'progress' => 10]);

        $tenant = Tenant::query()->find($job->tenant_id);

        if ($tenant === null) {
            $this->fail($job, 'Le tenant de cette demande a été supprimé.');

            return;
        }

        try {
            $content = $this->content->build(
                $tenant,
                (string) $job->start_date->toDateString(),
                (string) $job->end_date->toDateString(),
                $job->employee_ids ?? [],
                $job->options ?? [],
            );

            $job->update(['progress' => 60]);

            $bytes = $this->renderer->render($content, (string) $job->format);
            $path = $this->store($job, $bytes);

            $job->update([
                'status' => ReportJob::STATUS_DONE,
                'progress' => 100,
                'error' => null,
                'file_path' => $path,
                'size_bytes' => strlen($bytes),
                'finished_at' => now(),
                'expires_at' => now()->addHours((int) config('reports.ttl_hours')),
            ]);
        } catch (Throwable $exception) {
            Log::error('Génération de rapport en échec', [
                'job_id' => $jobId,
                'exception' => $exception->getMessage(),
            ]);

            // Le message d'exception n'est pas rendu au client : il peut porter
            // des détails d'implémentation. La trace reste dans les logs.
            $this->fail($job, 'La génération a échoué. Relancez la demande.');

            throw $exception;
        }
    }

    /**
     * Marque perdues les demandes qu'aucun worker ne traite plus, et retire du
     * disque les rapports échus.
     *
     * @return array{failed: int, purged: int}
     */
    public function purge(): array
    {
        $stale = now()->subMinutes((int) config('reports.stale_minutes'));

        $failed = ReportJob::query()
            ->allTenants()
            ->whereIn('status', [ReportJob::STATUS_PENDING, ReportJob::STATUS_RUNNING])
            ->where('updated_at', '<', $stale)
            ->update([
                'status' => ReportJob::STATUS_FAILED,
                'error' => 'Génération interrompue par un arrêt du serveur. Relancez la demande.',
                'finished_at' => now(),
            ]);

        $disk = Storage::disk((string) config('reports.disk'));
        $purged = 0;

        $expired = ReportJob::query()
            ->allTenants()
            ->whereNotNull('file_path')
            ->where('expires_at', '<', now())
            ->get();

        foreach ($expired as $job) {
            $disk->delete((string) $job->file_path);
            $job->update(['file_path' => null, 'size_bytes' => null]);
            $purged++;
        }

        return ['failed' => $failed, 'purged' => $purged];
    }

    private function fail(ReportJob $job, string $message): void
    {
        $job->update([
            'status' => ReportJob::STATUS_FAILED,
            'error' => $message,
            'finished_at' => now(),
        ]);
    }

    private function store(ReportJob $job, string $bytes): string
    {
        $path = sprintf(
            '%s/%s/%s.%s',
            trim((string) config('reports.path'), '/'),
            $job->tenant_id,
            $job->getKey(),
            $job->format,
        );

        Storage::disk((string) config('reports.disk'))->put($path, $bytes);

        return $path;
    }

    private function filename(ReportJob $job): string
    {
        return sprintf(
            'rapport-%s-%s.%s',
            $job->start_date->format('Y-m-d'),
            $job->end_date->format('Y-m-d'),
            $job->format,
        );
    }

    /**
     * Cloisonnement explicite : un identifiant de demande d'un autre tenant est
     * introuvable, pas interdit — le distinguer révélerait son existence.
     */
    private function find(Context $context, string $jobId): ReportJob
    {
        $query = ReportJob::query()->allTenants()->whereKey($jobId);

        $tenantId = $context->tenantForRead();

        if ($tenantId !== null) {
            $query->where('tenant_id', $tenantId);
        }

        $job = $query->first();

        if ($job === null) {
            throw new NotFound('JOB_NOT_FOUND', 'Aucune demande de rapport ne correspond à cet identifiant.');
        }

        return $job;
    }

    private function tenant(string $tenantId): Tenant
    {
        $tenant = Tenant::query()->find($tenantId);

        if ($tenant === null) {
            throw new NotFound('TENANT_NOT_FOUND', 'Tenant introuvable.');
        }

        return $tenant;
    }

    /**
     * Borne la plage demandée et refuse l'inversion.
     *
     * @return array{string, string}
     */
    private function boundedPeriod(string $start, string $end): array
    {
        $from = Carbon::createFromFormat('Y-m-d', $start)->startOfDay();
        $to = Carbon::createFromFormat('Y-m-d', $end)->startOfDay();

        if ($to->lessThan($from)) {
            throw new RuleViolation(
                'INVALID_PERIOD',
                'La date de fin ne peut pas précéder la date de début.',
            );
        }

        $maxDays = (int) config('reports.max_days');

        if ($from->diffInDays($to) + 1 > $maxDays) {
            throw new RuleViolation(
                'PERIOD_TOO_LONG',
                "La plage demandée dépasse {$maxDays} jours. Découpez la demande.",
                ['max_days' => $maxDays],
            );
        }

        return [$from->toDateString(), $to->toDateString()];
    }

    /**
     * Les employés désignés doivent appartenir au tenant : sans ce filtre, un
     * identifiant venu d'ailleurs ferait entrer les pointages d'un autre client
     * dans le rapport.
     *
     * @param  list<string>  $ids
     * @return list<string>
     */
    private function employeeIds(string $tenantId, array $ids): array
    {
        if ($ids === []) {
            return [];
        }

        // User ne porte pas le trait de cloisonnement — sa portée globale
        // appellerait auth() pendant la résolution du garde — donc le filtre
        // est écrit ici, comme partout ailleurs pour ce modèle.
        $known = User::query()
            ->where('tenant_id', $tenantId)
            ->whereIn('id', $ids)
            ->pluck('id')
            ->all();

        $unknown = array_values(array_diff($ids, $known));

        if ($unknown !== []) {
            throw new RuleViolation(
                'UNKNOWN_EMPLOYEES',
                'Certains employés désignés n\'appartiennent pas à ce tenant.',
                ['employee_ids' => $unknown],
            );
        }

        return array_values($known);
    }
}

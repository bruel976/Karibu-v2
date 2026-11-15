<?php

namespace App\Services\Payroll;

use App\Models\PayrollPeriod;
use App\Services\Support\ResourceService;
use App\Services\Webhooks\WebhookDispatcher;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;

/**
 * Périodes de paie et leur statut de figeage.
 */
class PayrollPeriodService extends ResourceService
{
    protected array $sortable = ['period', 'status', 'closed_at'];

    protected string $defaultSort = 'period';

    protected string $duplicateMessage = 'Cette période existe déjà pour ce tenant.';

    public function __construct(private readonly WebhookDispatcher $webhooks) {}

    protected function model(): string
    {
        return PayrollPeriod::class;
    }

    protected function applyFilters(Builder $query, Criteria $criteria, Context $context): void
    {
        if ($period = $criteria->text('status')) {
            $query->where('status', $period);
        }
    }

    protected function beforeCreate(Context $context, array $data): array
    {
        return $this->applyClosure($data);
    }

    protected function beforeUpdate(Context $context, Model $model, array $data): array
    {
        return $this->applyClosure($data);
    }

    protected function afterCreate(Context $context, Model $model): void
    {
        if ($model->status === 'closed') {
            $this->announceClosure($model);
        }
    }

    /**
     * L'évènement n'est émis qu'au franchissement : une période déjà fermée que
     * l'on réenregistre ne doit pas relancer les traitements du client.
     *
     * @param  array<string, mixed>  $previous
     */
    protected function afterUpdate(Context $context, Model $model, array $previous): void
    {
        if ($model->status === 'closed' && ($previous['status'] ?? null) !== 'closed') {
            $this->announceClosure($model);
        }
    }

    private function announceClosure(Model $model): void
    {
        $this->webhooks->dispatch('period.closed', (string) $model->tenant_id, [
            'period' => $model->period,
            'closed_at' => $model->closed_at?->toIso8601String(),
        ]);
    }

    /**
     * La date de fermeture suit le statut : elle est posée à la fermeture et
     * effacée à la réouverture, pour qu'aucune période ouverte ne traîne une
     * date de fermeture périmée.
     *
     * @param  array<string, mixed>  $data
     * @return array<string, mixed>
     */
    private function applyClosure(array $data): array
    {
        if (($data['status'] ?? 'open') === 'closed') {
            $data['closed_at'] = now();
        } else {
            $data['closed_at'] = null;
        }

        return $data;
    }
}

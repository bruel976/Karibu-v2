<?php

namespace App\Services\Platform;

use App\Jobs\ProcessGdprRequestJob;
use App\Models\GdprRequest;
use App\Services\Support\ResourceService;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;

/**
 * Demandes RGPD : export ou suppression des données d'un utilisateur.
 *
 * Une demande enregistrée est immédiatement mise en file : le droit d'accès et
 * le droit à l'effacement ont des délais légaux, et une demande qui attendrait
 * un geste manuel les consommerait sans que personne ne le voie.
 */
class GdprRequestService extends ResourceService
{
    protected bool $tenantScoped = false;

    protected array $sortable = ['created_at', 'processed_at', 'status'];

    protected string $defaultSort = 'created_at';

    protected array $listRelations = ['user:id,last_name,first_name,phone,tenant_id'];

    protected array $detailRelations = ['user:id,last_name,first_name,phone,tenant_id'];

    protected function model(): string
    {
        return GdprRequest::class;
    }

    protected function afterCreate(Context $context, Model $model): void
    {
        // Le statut vient du défaut de la colonne quand il n'est pas transmis :
        // l'instance fraîchement créée ne le porte pas encore, d'où le repli.
        // Une demande créée directement traitée — reprise d'historique — n'est
        // pas rejouée.
        if (($model->getAttribute('status') ?? 'pending') === 'pending') {
            ProcessGdprRequestJob::dispatch((string) $model->getKey());
        }
    }

    protected function applyFilters(Builder $query, Criteria $criteria, Context $context): void
    {
        foreach (['status', 'type', 'user_id'] as $column) {
            if ($value = $criteria->text($column)) {
                $query->where($column, $value);
            }
        }
    }

    /**
     * La date de traitement est posée par le passage au statut traitée : elle ne
     * se saisit pas à la main.
     */
    protected function beforeUpdate(Context $context, Model $model, array $data): array
    {
        if (($data['status'] ?? null) === 'processed') {
            $data['processed_at'] = now();
        }

        return $data;
    }
}

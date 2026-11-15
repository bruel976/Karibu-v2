<?php

namespace App\Services\Pointages;

use App\Exceptions\Domain\NotFound;
use App\Models\PointageAnomaly;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

/**
 * Anomalies constatées sur un pointage.
 *
 * La table ne porte pas de tenant_id : le cloisonnement vient du pointage
 * parent, résolu par PointageService. Passer par lui plutôt que par la table
 * garantit qu'aucune anomalie d'un autre tenant n'est atteignable.
 */
class PointageAnomalyService
{
    private const SORTABLE = ['detected_at', 'type'];

    public function __construct(private readonly PointageService $pointages) {}

    public function paginate(Context $context, string $pointageId, Criteria $criteria): LengthAwarePaginator
    {
        $query = $this->pointages->pointage($context, $pointageId)->anomalies()->getQuery();

        if ($status = $criteria->text('statut')) {
            $query->where('status', $status);
        }

        $column = $criteria->sort !== null && in_array($criteria->sort, self::SORTABLE, true)
            ? $criteria->sort
            : 'detected_at';

        return $query->orderBy($column, $criteria->direction)->paginate(perPage: $criteria->perPage);
    }

    public function find(Context $context, string $pointageId, string $anomalyId): PointageAnomaly
    {
        $anomaly = $this->pointages->pointage($context, $pointageId)
            ->anomalies()
            ->whereKey($anomalyId)
            ->first();

        if ($anomaly === null) {
            throw new NotFound('RESOURCE_NOT_FOUND', 'Cette ressource est introuvable.');
        }

        return $anomaly;
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function create(Context $context, string $pointageId, array $data): PointageAnomaly
    {
        $pointage = $this->pointages->pointage($context, $pointageId);

        $anomaly = $pointage->anomalies()->create($data + ['source' => PointageAnomaly::SOURCE_MANUAL]);

        $this->pointages->recomputeStatus($pointage);

        return $anomaly;
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function update(Context $context, string $pointageId, string $anomalyId, array $data): PointageAnomaly
    {
        $anomaly = $this->find($context, $pointageId, $anomalyId);

        $anomaly->update($data);

        return $anomaly->refresh();
    }

    /**
     * Résout ou justifie une anomalie, puis recalcule le statut du pointage :
     * une fois la dernière anomalie ouverte traitée, la mission redevient ce
     * qu'elle est — terminée si le départ est pointé, en cours sinon.
     */
    public function resolve(Context $context, string $pointageId, string $anomalyId, string $action, ?string $note): PointageAnomaly
    {
        $anomaly = $this->find($context, $pointageId, $anomalyId);

        $anomaly->update([
            'status' => $action,
            'resolved_at' => now(),
            'resolved_by' => $context->actor->getKey(),
            'resolution_note' => $note,
        ]);

        $this->pointages->recomputeStatus($anomaly->pointage);

        return $anomaly->refresh();
    }

    public function delete(Context $context, string $pointageId, string $anomalyId): void
    {
        $anomaly = $this->find($context, $pointageId, $anomalyId);
        $pointage = $anomaly->pointage;

        $anomaly->delete();

        $this->pointages->recomputeStatus($pointage);
    }
}

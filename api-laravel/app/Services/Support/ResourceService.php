<?php

namespace App\Services\Support;

use App\Exceptions\Domain\Conflict;
use App\Exceptions\Domain\NotFound;
use App\Exceptions\Domain\RuleViolation;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\QueryException;

/**
 * Socle de la couche métier pour une ressource cloisonnée.
 *
 * C'est la frontière avec la couche de persistance : Eloquent, le constructeur
 * de requêtes et les codes d'erreur de MySQL ne sont connus qu'ici et dans les
 * services qui en héritent. La couche présentation n'en voit rien, elle reçoit
 * des modèles et des paginateurs.
 *
 * Les services concrets se contentent en général de déclarer leur modèle, leurs
 * colonnes triables et leurs filtres ; les règles propres au domaine passent par
 * les crochets avantCreation(), avantModification() et avantSuppression().
 */
abstract class ResourceService
{
    /**
     * @return class-string<Model>
     */
    abstract protected function model(): string;

    /**
     * Colonnes acceptées pour le tri, et colonne retenue à défaut.
     *
     * @var list<string>
     */
    protected array $sortable = [];

    protected string $defaultSort = 'created_at';

    /**
     * La table porte-t-elle un tenant_id à cloisonner ?
     */
    protected bool $tenantScoped = true;

    protected string $tenantColumn = 'tenant_id';

    /**
     * Colonnes renvoyées en liste : sert à écarter les colonnes volumineuses.
     *
     * @var list<string>
     */
    protected array $listColumns = ['*'];

    /**
     * @var list<string>
     */
    protected array $listRelations = [];

    /**
     * @var list<string>
     */
    protected array $detailRelations = [];

    protected string $duplicateMessage = 'Cette ressource existe déjà.';

    public function paginate(Context $context, Criteria $criteria): LengthAwarePaginator
    {
        $query = $this->query($context);

        if ($this->listRelations !== []) {
            $query->with($this->listRelations);
        }

        $this->applyFilters($query, $criteria, $context);
        $this->applySort($query, $criteria);

        return $query->paginate(perPage: $criteria->perPage, columns: $this->listColumns);
    }

    /**
     * Fiche détaillée, avec ses relations.
     */
    public function find(Context $context, string $id): Model
    {
        $model = $this->resolve($context, $id);

        return $this->detailRelations === [] ? $model : $model->load($this->detailRelations);
    }

    /**
     * Ligne seule, sans ses relations : c'est ce dont les écritures ont besoin,
     * et cela évite qu'une mise à jour ne réponde plus que ce qu'elle a changé.
     */
    protected function resolve(Context $context, string $id): Model
    {
        $model = $this->query($context)->find($id);

        if ($model === null) {
            // Une ressource d'un autre tenant est introuvable, pas interdite :
            // un 403 révélerait son existence.
            throw new NotFound('RESOURCE_NOT_FOUND', 'Cette ressource est introuvable.');
        }

        return $model;
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function create(Context $context, array $data): Model
    {
        if ($this->tenantScoped) {
            $data[$this->tenantColumn] = $context->tenantForWrite();
        }

        $data = $this->beforeCreate($context, $data);

        $model = $this->withoutConflict(fn (): Model => $this->model()::create($data));

        $this->afterCreate($context, $model);

        return $model;
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function update(Context $context, string $id, array $data): Model
    {
        $model = $this->resolve($context, $id);

        // Le tenant d'une ressource cloisonnée ne se change pas par une mise à
        // jour. Les services qui résolvent le tenant eux-mêmes — users, dont le
        // rattachement dépend du rôle — gardent la main sur ce champ.
        if ($this->tenantScoped) {
            unset($data[$this->tenantColumn]);
        }

        $data = $this->beforeUpdate($context, $model, $data);

        $previous = $model->getOriginal();

        $model = $this->withoutConflict(function () use ($model, $data): Model {
            $model->update($data);

            return $model->refresh();
        });

        $this->afterUpdate($context, $model, $previous);

        return $model;
    }

    public function delete(Context $context, string $id): void
    {
        $model = $this->resolve($context, $id);

        $this->beforeDelete($context, $model);

        try {
            $model->delete();
        } catch (QueryException $exception) {
            // Le schéma protège les entités métier par des clés étrangères
            // RESTRICT : le refus de la base est une règle du domaine.
            if ($this->mysqlErrorCode($exception) === 1451) {
                throw new Conflict(
                    'RESOURCE_IN_USE',
                    'Cette ressource est référencée ailleurs et ne peut pas être supprimée.',
                );
            }

            throw $exception;
        }
    }

    /**
     * Requête de base, déjà cloisonnée sur le tenant de l'acteur.
     *
     * @return Builder<covariant Model>
     */
    protected function query(Context $context): Builder
    {
        $query = $this->model()::query();

        if (! $this->tenantScoped) {
            return $query;
        }

        $tenant = $context->tenantForRead();

        if ($tenant !== null) {
            $query->where($query->getModel()->qualifyColumn($this->tenantColumn), $tenant);
        }

        return $query;
    }

    /**
     * Filtres propres à la ressource.
     *
     * @param  Builder<covariant Model>  $query
     */
    protected function applyFilters(Builder $query, Criteria $criteria, Context $context): void
    {
        //
    }

    /**
     * @param  Builder<covariant Model>  $query
     */
    protected function applySort(Builder $query, Criteria $criteria): void
    {
        $column = $criteria->sort !== null && in_array($criteria->sort, $this->sortable, true)
            ? $criteria->sort
            : $this->defaultSort;

        $query->orderBy($column, $criteria->direction);
    }

    /**
     * Recherche plein texte simple sur quelques colonnes.
     *
     * @param  Builder<covariant Model>  $query
     * @param  list<string>  $columns
     */
    protected function applySearch(Builder $query, Criteria $criteria, array $columns, string $key = 'recherche'): void
    {
        $term = $criteria->text($key);

        if ($term === null) {
            return;
        }

        $query->where(function (Builder $sub) use ($columns, $term): void {
            foreach ($columns as $column) {
                $sub->orWhere($column, 'like', "%{$term}%");
            }
        });
    }

    /**
     * @param  array<string, mixed>  $data
     * @return array<string, mixed>
     */
    protected function beforeCreate(Context $context, array $data): array
    {
        return $data;
    }

    /**
     * @param  array<string, mixed>  $data
     * @return array<string, mixed>
     */
    protected function beforeUpdate(Context $context, Model $model, array $data): array
    {
        return $data;
    }

    protected function beforeDelete(Context $context, Model $model): void
    {
        //
    }

    /**
     * Après l'écriture, la ligne existant en base.
     *
     * C'est ici que se posent les effets qui exigent la ressource écrite :
     * l'émission d'un webhook, par exemple, doit annoncer un fait, pas une
     * intention. Un before* ne le pourrait pas — l'écriture peut encore échouer.
     */
    protected function afterCreate(Context $context, Model $model): void
    {
        //
    }

    /**
     * @param  array<string, mixed>  $previous  attributs avant écriture, pour
     *                                          qu'un effet puisse dépendre d'un
     *                                          changement d'état et non d'un
     *                                          simple enregistrement
     */
    protected function afterUpdate(Context $context, Model $model, array $previous): void
    {
        //
    }

    /**
     * Exige qu'une référence désigne une ligne du même tenant.
     *
     * Une règle exists: de validation porte sur la table brute : elle garantit
     * que la ligne existe, pas qu'elle appartienne au tenant. Le scope global
     * n'y supplée pas, il ne filtre rien pour un super_admin.
     *
     * @param  class-string<Model>  $model
     */
    protected function requireSameTenant(
        string $model,
        ?string $id,
        string $tenantId,
        string $code,
        string $message,
    ): void {
        if ($id === null || $id === '') {
            return;
        }

        $belongs = $model::query()
            ->withoutGlobalScope('tenant')
            ->where('tenant_id', $tenantId)
            ->whereKey($id)
            ->exists();

        if (! $belongs) {
            throw new RuleViolation($code, $message);
        }
    }

    /**
     * Traduit un conflit d'unicité de la base en refus métier.
     *
     * @template TValeur
     *
     * @param  callable(): TValeur  $write
     * @return TValeur
     */
    protected function withoutConflict(callable $write): mixed
    {
        try {
            return $write();
        } catch (QueryException $exception) {
            if ($this->mysqlErrorCode($exception) === 1062) {
                throw new Conflict('DUPLICATE_RESOURCE', $this->duplicateMessage);
            }

            throw $exception;
        }
    }

    protected function mysqlErrorCode(QueryException $exception): ?int
    {
        $code = $exception->errorInfo[1] ?? null;

        return is_int($code) ? $code : null;
    }
}

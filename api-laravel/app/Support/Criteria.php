<?php

namespace App\Support;

use Illuminate\Http\Request;

/**
 * Critères de lecture d'une collection : filtres, tri, pagination.
 *
 * Extraits de la requête par la couche présentation, puis transmis tels quels à
 * la couche métier. Le tri n'est pas validé ici : chaque service déclare les
 * colonnes qu'il accepte, et retombe sur la sienne par défaut.
 */
final readonly class Criteria
{
    public const PER_PAGE = 25;

    public const PER_PAGE_MAX = 200;

    /**
     * @param  array<string, mixed>  $filters
     */
    public function __construct(
        public array $filters = [],
        public ?string $sort = null,
        public string $direction = 'desc',
        public int $perPage = self::PER_PAGE,
    ) {}

    public static function from(Request $request): self
    {
        $perPage = (int) $request->integer('per_page', self::PER_PAGE);

        return new self(
            filters: $request->query(),
            sort: $request->filled('sort') ? $request->string('sort')->toString() : null,
            direction: $request->string('direction')->lower()->toString() === 'asc' ? 'asc' : 'desc',
            perPage: max(1, min($perPage, self::PER_PAGE_MAX)),
        );
    }

    public function has(string $key): bool
    {
        $value = $this->filters[$key] ?? null;

        return $value !== null && $value !== '' && $value !== [];
    }

    public function text(string $key): ?string
    {
        return $this->has($key) ? trim((string) $this->filters[$key]) : null;
    }

    public function boolean(string $key): ?bool
    {
        if (! $this->has($key)) {
            return null;
        }

        return filter_var($this->filters[$key], FILTER_VALIDATE_BOOLEAN, FILTER_NULL_ON_FAILURE) ?? false;
    }

    /**
     * Vrai seulement si le drapeau est présent et vrai.
     */
    public function flag(string $key): bool
    {
        return $this->boolean($key) === true;
    }
}

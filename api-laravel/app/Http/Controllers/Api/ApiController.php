<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\User;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * Socle de la couche présentation : l'enveloppe de réponse du projet.
 *
 * Succès : { "data": ... }, éventuellement accompagné de { "meta": ... }.
 * Erreur  : { "error": { "code", "message", "details"? } }.
 *
 * Cette classe ne sait ni construire une requête, ni lire un code d'erreur de
 * MySQL, ni cloisonner sur un tenant : tout cela appartient à la couche métier.
 * Un contrôleur qui aurait besoin de ces gestes indique qu'une règle est en
 * train de s'écrire du mauvais côté de la frontière.
 */
abstract class ApiController extends Controller
{
    protected function data(mixed $data, int $status = Response::HTTP_OK): JsonResponse
    {
        return response()->json(['data' => $data], $status);
    }

    protected function created(mixed $data): JsonResponse
    {
        return $this->data($data, Response::HTTP_CREATED);
    }

    protected function noContent(): JsonResponse
    {
        return response()->json(null, Response::HTTP_NO_CONTENT);
    }

    /**
     * @param  array<string, mixed>  $details
     */
    protected function error(string $code, string $message, int $status, array $details = []): JsonResponse
    {
        $error = ['code' => $code, 'message' => $message];

        if ($details !== []) {
            $error['details'] = $details;
        }

        return response()->json(['error' => $error], $status);
    }

    /**
     * Enveloppe une collection paginée renvoyée par la couche métier.
     */
    protected function paginated(LengthAwarePaginator $paginator): JsonResponse
    {
        return response()->json([
            'data' => $paginator->items(),
            'meta' => [
                'page' => $paginator->currentPage(),
                'per_page' => $paginator->perPage(),
                'total' => $paginator->total(),
                'last_page' => $paginator->lastPage(),
            ],
        ]);
    }

    /**
     * Utilisateur authentifié. Les routes passent toutes par le middleware
     * permission, qui refuse déjà les requêtes anonymes.
     */
    protected function currentUser(Request $request): User
    {
        $user = $request->user();

        abort_unless($user instanceof User, Response::HTTP_UNAUTHORIZED);

        return $user;
    }

    /**
     * Règle de taille d'un champ base64 : signature, photo ou logo.
     *
     * Ces colonnes sont des longText ; le plafond est applicatif, il n'existe
     * pas en base. Les valeurs sont dans config/api.php.
     */
    protected function maxSize(string $type): string
    {
        return 'max:'.(int) config("api.taille_max.{$type}");
    }
}

<?php

namespace App\Services\Webhooks;

use App\Models\WebhookSubscription;
use App\Services\Support\ResourceService;
use App\Support\Context;
use App\Support\Criteria;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Str;

/**
 * Abonnements webhook d'un tenant.
 *
 * Le secret de signature est généré par le serveur et montré une seule fois. Il
 * est conservé chiffré, non haché : il sert à calculer la signature que
 * l'intégrateur vérifiera avec le même secret.
 *
 * L'URL est contrôlée à l'enregistrement par la règle de validation
 * App\Rules\UrlWebhook, et de nouveau — intégralement, DNS compris — juste
 * avant chaque livraison. Les deux passent par TargetGuard, qui porte la seule
 * classification des adresses du projet.
 */
class WebhookService extends ResourceService
{
    private const SECRET_LENGTH = 48;

    protected array $sortable = ['url', 'created_at'];

    protected string $defaultSort = 'created_at';

    protected function model(): string
    {
        return WebhookSubscription::class;
    }

    protected function applyFilters(Builder $query, Criteria $criteria, Context $context): void
    {
        if (($active = $criteria->boolean('is_active')) !== null) {
            $query->where('is_active', $active);
        }
    }

    /**
     * Crée l'abonnement et renvoie le secret en clair, la seule fois où il est
     * visible.
     *
     * @param  array<string, mixed>  $data
     * @return array<string, mixed>
     */
    public function createWithSecret(Context $context, array $data): array
    {
        $secret = Str::random(self::SECRET_LENGTH);

        $webhook = $this->create($context, $data + ['secret' => $secret]);

        return $webhook->toArray() + ['secret' => $secret];
    }

    /**
     * Régénère le secret de signature : l'ancien cesse aussitôt d'être valable,
     * et les livraisons déjà signées avec lui ne sont pas resignées — leur
     * signature reste vérifiable avec le secret qui l'a produite tant que
     * l'intégrateur ne l'a pas remplacé.
     *
     * @return array<string, mixed>
     */
    public function regenerateSecret(Context $context, string $id): array
    {
        $webhook = $this->resolve($context, $id);

        $secret = Str::random(self::SECRET_LENGTH);

        $webhook->update(['secret' => $secret]);

        return $webhook->refresh()->toArray() + ['secret' => $secret];
    }
}

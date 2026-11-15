<?php

namespace Database\Seeders;

use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

/**
 * Catalogue commercial livré par défaut : options de la plateforme, forfaits, et
 * les options que chaque forfait accorde.
 *
 * Sans ces lignes, une installation neuve n'a aucun forfait à vendre et les
 * routes protégées par une option refusent tout le monde. Le contenu reprend la
 * grille de l'API Express, slugs anglicisés.
 *
 * Rejouable : chaque ligne est posée par upsert et l'appartenance des options
 * aux forfaits est réalignée sur cette liste.
 */
class CatalogueSeeder extends Seeder
{
    /**
     * @var list<array{slug: string, name: string, description: string}>
     */
    private const OPTIONS = [
        ['slug' => 'sms', 'name' => 'Notifications SMS', 'description' => 'Envoi de SMS pour les codes de connexion et les alertes.'],
        ['slug' => 'advanced_reports', 'name' => 'Rapports personnalisés', 'description' => 'Rapports sur plage libre, générés en tâche de fond.'],
        ['slug' => 'pdf_export', 'name' => 'Export PDF', 'description' => 'Export PDF des pointages et des fiches employés.'],
        ['slug' => 'geolocation', 'name' => 'Vérification GPS', 'description' => 'Contrôle de la position lors des pointages.'],
        ['slug' => 'api_access', 'name' => 'Accès API externe', 'description' => "Accès à l'API pour les intégrations tierces."],
    ];

    /**
     * Prix en euros entiers ; 0 signifie « sur devis ».
     *
     * @var list<array{id: string, name: string, monthly_price: int, description: string, options: list<string>}>
     */
    private const PLANS = [
        [
            'id' => 'starter',
            'description' => 'Idéal pour les petites structures.',
            'name' => 'Starter',
            'monthly_price' => 29,
            'options' => ['pdf_export'],
        ],
        [
            'id' => 'pro',
            'description' => 'Pour les équipes en croissance.',
            'name' => 'Pro',
            'monthly_price' => 49,
            'options' => ['pdf_export', 'advanced_reports', 'geolocation'],
        ],
        [
            'id' => 'business',
            'description' => 'Solution complète multi-sites.',
            'name' => 'Business',
            'monthly_price' => 99,
            'options' => ['pdf_export', 'advanced_reports', 'geolocation', 'sms'],
        ],
        [
            'id' => 'enterprise',
            'description' => 'Sur devis — accompagnement personnalisé.',
            'name' => 'Entreprise',
            'monthly_price' => 0,
            'options' => ['pdf_export', 'advanced_reports', 'geolocation', 'sms', 'api_access'],
        ],
    ];

    public function run(): void
    {
        DB::table('platform_options')->upsert(
            collect(self::OPTIONS)
                ->map(fn (array $option) => $option + ['id' => (string) Str::uuid7(), 'is_active' => true])
                ->all(),
            ['slug'],
            ['name', 'description', 'is_active'],
        );

        DB::table('plans')->upsert(
            collect(self::PLANS)
                ->map(fn (array $plan) => [
                    'id' => $plan['id'],
                    'name' => $plan['name'],
                    'monthly_price' => $plan['monthly_price'],
                    'description' => $plan['description'],
                    'is_active' => true,
                ])
                ->all(),
            ['id'],
            ['name', 'monthly_price', 'description', 'is_active'],
        );

        $memberships = collect(self::PLANS)
            ->flatMap(fn (array $plan) => collect($plan['options'])
                ->map(fn (string $slug) => ['plan_id' => $plan['id'], 'option_slug' => $slug])
                ->all())
            ->all();

        DB::table('plan_options')->insertOrIgnore($memberships);

        // Une option retirée de la grille est retirée des forfaits : sans cela,
        // un forfait continuerait d'accorder ce que le catalogue ne vend plus.
        $pairs = collect($memberships)
            ->map(fn (array $line) => $line['plan_id'].'|'.$line['option_slug'])
            ->all();

        DB::table('plan_options')
            ->whereIn('plan_id', collect(self::PLANS)->pluck('id'))
            ->whereNotIn(DB::raw("CONCAT(plan_id, '|', option_slug)"), $pairs)
            ->delete();
    }
}

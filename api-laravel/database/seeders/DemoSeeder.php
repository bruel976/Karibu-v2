<?php

namespace Database\Seeders;

use App\Models\Beneficiary;
use App\Models\Invoice;
use App\Models\PayrollPeriod;
use App\Models\Plan;
use App\Models\PointageAnomaly;
use App\Models\PointageSession;
use App\Models\Role;
use App\Models\Subscription;
use App\Models\Tenant;
use App\Models\User;
use Carbon\CarbonImmutable;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use LogicException;

/**
 * Jeu de démonstration opt-in, jamais appelé par DatabaseSeeder :
 *
 *     php artisan db:seed --class=DemoSeeder
 *
 * Crée une entreprise cliente complète (forfait Pro, abonnement actif,
 * référent connecté avec un mot de passe de démo connu, employés avec leur
 * configuration de paie, bénéficiaires, trois semaines de pointages,
 * anomalies dans les trois états, période de paie ouverte, facture payée et
 * facture en attente) pour que les tableaux de bord de la plateforme et du
 * tenant montrent autre chose que du vide.
 *
 * Rejouable : l'existant de démonstration est repris par clés stables
 * (code du tenant, e-mails, numéros de facture) et les pointages sont
 * reconstruits. Refuse de tourner en production.
 */
class DemoSeeder extends Seeder
{
    public const TENANT_CODE = 'demo';

    public const REFERENT_EMAIL = 'referent@demo.karibu-dagoni.test';

    public const REFERENT_PASSWORD = 'DemoPassword123!';

    private const SIGNATURE = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8Xw8AAwMCAO+ip1sAAAAASUVORK5CYII=';

    /**
     * Coordonnées de Mamoudzou et communes voisines, dans le territoire que
     * le détecteur d'anomalies accepte pour Mayotte.
     *
     * @var list<array{0: float, 1: float, 2: string}>
     */
    private const PLACES = [
        [-12.7800, 45.1600, 'Place de la République, Mamoudzou'],
        [-12.8300, 45.1700, 'Rue du Stade, Mamoudzou'],
        [-12.8000, 45.1400, 'Kawéni, Mamoudzou'],
        [-12.7600, 45.1900, 'Passamainty, Mamoudzou'],
    ];

    public function run(): void
    {
        if (app()->environment('production')) {
            throw new LogicException(
                'DemoSeeder est refusé en production : il pose un mot de passe de démo connu de tous.'
            );
        }

        // Sur une base neuve, le catalogue doit exister avant le tenant démo.
        $this->call(PermissionMatrixSeeder::class);
        $this->call(CatalogueSeeder::class);

        $plan = Plan::query()->findOrFail('pro');

        DB::transaction(function () use ($plan) {
            $tenant = $this->tenant($plan);
            $referent = $this->referent($tenant);
            $tenant->update(['contact_user_id' => $referent->getKey()]);

            $employees = $this->employees($tenant);
            $beneficiaries = $this->beneficiaries($tenant);

            $this->subscription($tenant, $plan);
            $this->invoices($tenant, $plan);
            $this->payrollPeriod($tenant);
            $this->pointages($tenant, $referent, $employees, $beneficiaries);
        });

        $this->command?->info('Démonstration prête : entreprise « Clinique de Mamoudzou » (code demo, forfait Pro).');
        $this->command?->info('Référent : '.self::REFERENT_EMAIL.' / '.self::REFERENT_PASSWORD);
    }

    private function tenant(Plan $plan): Tenant
    {
        return Tenant::query()->updateOrCreate(
            ['code' => self::TENANT_CODE],
            [
                'name' => 'Clinique de Mamoudzou',
                'siret' => '90123456700021',
                'address' => '12 rue des Bougainvilliers, 97600 Mamoudzou',
                'plan_id' => $plan->getKey(),
                'status' => 'active',
                'expires_on' => now()->addMonths(11)->toDateString(),
                'mrr' => (float) $plan->monthly_price,
                'signature_required' => true,
                'geolocation_required' => true,
                // Le forfait Pro n'inclut pas les SMS : le réglage reste éteint
                // et l'écran de paramètres le grise avec explication.
                'sms_notifications' => false,
                'standard_start_time' => '08:00:00',
                'late_threshold_minutes' => 15,
                'min_duration_minutes' => 60,
                'payroll_target_software' => 'generic',
                'payroll_management_mode' => null,
                'payroll_night_start' => '21:00:00',
                'payroll_night_end' => '06:00:00',
            ],
        );
    }

    private function referent(Tenant $tenant): User
    {
        return User::query()->updateOrCreate(
            ['email' => self::REFERENT_EMAIL],
            [
                'first_name' => 'Haoulia',
                'last_name' => 'Madi',
                'phone' => '0639001000',
                'tenant_id' => $tenant->getKey(),
                'role' => Role::TENANT_ADMIN,
                'status' => 'active',
                // Mot de passe de démo connu : c'est tout l'intérêt du seeder, et
                // la raison pour laquelle il refuse la production.
                'password_hash' => Hash::make(self::REFERENT_PASSWORD),
                'password_reset_required' => false,
            ],
        );
    }

    /**
     * @return list<User>
     */
    private function employees(Tenant $tenant): array
    {
        $people = [
            ['Fatima', "M'Bae", 'fatima.mbae@demo.karibu-dagoni.test', '0639001001', 'MAT001', 'CDI'],
            ['Ibrahim', 'Abdou', 'ibrahim.abdou@demo.karibu-dagoni.test', '0639001002', 'MAT002', 'CDI'],
            ['Sitti', 'Halima', 'sitti.halima@demo.karibu-dagoni.test', '0639001003', 'MAT003', 'CDD'],
        ];

        return array_map(
            fn (array $person) => User::query()->updateOrCreate(
                ['email' => $person[2]],
                [
                    'first_name' => $person[0],
                    'last_name' => $person[1],
                    'phone' => $person[3],
                    'tenant_id' => $tenant->getKey(),
                    'role' => Role::EMPLOYEE,
                    'status' => 'active',
                    'payroll_number' => $person[4],
                    'payroll_contract_type' => $person[5],
                    'payroll_quota_minutes' => 9100,
                    'payroll_quota_period' => 'monthly',
                    // Pas de mot de passe : première connexion par code OTP,
                    // comme un vrai employé invité.
                    'password_hash' => null,
                    'password_reset_required' => true,
                ],
            ),
            $people,
        );
    }

    /**
     * @return list<Beneficiary>
     */
    private function beneficiaries(Tenant $tenant): array
    {
        $people = [
            ['Mariam', 'Saïd', '5 rue des Flamboyants, Bandraboua', '0639002001'],
            ['Moussa', 'Ahamada', '18 route de la Plage, Bouéni', '0639002002'],
            ['Zaïna', 'Bacar', '3 impasse des Cocotiers, Koungou', '0639002003'],
            ['Ali', 'Abdallah', '27 rue du Lycée, Mamoudzou', '0639002004'],
        ];

        return array_map(
            fn (array $person) => Beneficiary::query()->updateOrCreate(
                ['tenant_id' => $tenant->getKey(), 'last_name' => $person[1], 'first_name' => $person[0]],
                ['address' => $person[2], 'phone' => $person[3], 'status' => 'active'],
            ),
            $people,
        );
    }

    private function subscription(Tenant $tenant, Plan $plan): void
    {
        Subscription::query()->withoutGlobalScope('tenant')->updateOrCreate(
            ['tenant_id' => $tenant->getKey(), 'plan_id' => $plan->getKey()],
            [
                'starts_on' => now()->startOfMonth()->toDateString(),
                'ends_on' => $tenant->expires_on,
                'status' => 'active',
            ],
        );
    }

    private function invoices(Tenant $tenant, Plan $plan): void
    {
        $amount = (float) $plan->monthly_price;

        // Une facture payée (le mois dernier) et une en attente (ce mois-ci) :
        // la plateforme affiche un MRR non nul et un impayé à relancer.
        Invoice::query()->updateOrCreate(
            ['tenant_id' => $tenant->getKey(), 'number' => 'DEMO-'.now()->subMonth()->format('Ymd').'-001'],
            [
                'issued_on' => now()->subMonth()->startOfMonth()->toDateString(),
                'due_on' => now()->subMonth()->startOfMonth()->addDays(15)->toDateString(),
                'amount_excl_tax' => $amount,
                'amount_incl_tax' => $amount,
                'status' => 'paid',
            ],
        );

        Invoice::query()->updateOrCreate(
            ['tenant_id' => $tenant->getKey(), 'number' => 'DEMO-'.now()->format('Ymd').'-002'],
            [
                'issued_on' => now()->startOfMonth()->toDateString(),
                'due_on' => now()->startOfMonth()->addDays(15)->toDateString(),
                'amount_excl_tax' => $amount,
                'amount_incl_tax' => $amount,
                'status' => 'pending',
            ],
        );
    }

    private function payrollPeriod(Tenant $tenant): void
    {
        PayrollPeriod::query()->updateOrCreate(
            ['tenant_id' => $tenant->getKey(), 'period' => now()->format('Y-m')],
            ['status' => 'open', 'closed_at' => null],
        );
    }

    /**
     * @param  list<User>  $employees
     * @param  list<Beneficiary>  $beneficiaries
     */
    private function pointages(Tenant $tenant, User $referent, array $employees, array $beneficiaries): void
    {
        // Reconstruire plutôt qu'empiler : la démo reste identique d'un run à l'autre.
        PointageSession::query()
            ->where('tenant_id', $tenant->getKey())
            ->delete();

        $days = [];
        $cursor = CarbonImmutable::now()->subDay();
        while (count($days) < 15) {
            if ($cursor->isWeekday()) {
                $days[] = $cursor;
            }
            $cursor = $cursor->subDay();
        }

        foreach (array_reverse($days) as $index => $day) {
            $date = $day->toDateString();
            $employee = $employees[$index % count($employees)];
            $beneficiary = $beneficiaries[$index % count($beneficiaries)];
            [$lat, $lng, $address] = self::PLACES[$index % count(self::PLACES)];

            $attributes = [
                'tenant_id' => $tenant->getKey(),
                'employee_id' => $employee->getKey(),
                'beneficiary_id' => $beneficiary->getKey(),
                'employee_name' => $employee->full_name,
                'date' => $date,
                'arrival_time' => '08:00:00',
                'arrival_timestamp' => $date.' 08:00:00',
                'arrival_lat' => $lat,
                'arrival_lng' => $lng,
                'arrival_address' => $address,
                'arrival_gps_accuracy' => 8.5,
                'arrival_employee_signature' => self::SIGNATURE,
                'arrival_beneficiary_signature' => self::SIGNATURE,
                'arrival_beneficiary_name' => trim($beneficiary->first_name.' '.$beneficiary->last_name),
                'departure_time' => $index % 2 === 0 ? '17:00:00' : '12:00:00',
                'departure_timestamp' => $date.' '.($index % 2 === 0 ? '17:00:00' : '12:00:00'),
                'departure_lat' => $lat,
                'departure_lng' => $lng,
                'departure_address' => $address,
                'departure_gps_accuracy' => 8.5,
                'departure_employee_signature' => self::SIGNATURE,
                'departure_beneficiary_signature' => self::SIGNATURE,
                'status' => 'completed',
            ];

            $anomalies = [];

            // Quatre cas d'école, un par anomalie emblématique, couvrant les
            // trois états du cycle de vie.
            if ($index === 12) {
                $attributes['arrival_time'] = '09:10:00';
                $attributes['arrival_timestamp'] = $date.' 09:10:00';
                $attributes['status'] = 'anomaly';
                $anomalies[] = ['type' => 'late_arrival', 'message' => 'Arrivée tardive (plus de 15 min après 08:00).', 'status' => 'open'];
            }
            if ($index === 9) {
                $attributes['arrival_employee_signature'] = null;
                $anomalies[] = ['type' => 'missing_signature', 'message' => "Signature manquante à l'arrivée.", 'status' => 'resolved', 'resolution_note' => 'Signature récupérée sur papier et classée au dossier.'];
            }
            if ($index === 7) {
                $attributes['arrival_lat'] = 48.8566;
                $attributes['arrival_lng'] = 2.3522;
                $attributes['departure_lat'] = 48.8566;
                $attributes['departure_lng'] = 2.3522;
                $attributes['status'] = 'anomaly';
                $anomalies[] = ['type' => 'implausible_geolocation', 'message' => 'Coordonnées GPS incohérentes avec le territoire de Mayotte.', 'status' => 'open'];
            }
            if ($index === 5) {
                $attributes['arrival_gps_accuracy'] = 850.0;
                $attributes['departure_gps_accuracy'] = 850.0;
                $anomalies[] = ['type' => 'imprecise_geolocation', 'message' => 'Précision GPS insuffisante (850 m).', 'status' => 'dismissed', 'resolution_note' => 'Domicile en zone creuse : adresse vérifiée, justifiée.'];
            }

            $session = PointageSession::create($attributes);

            foreach ($anomalies as $anomaly) {
                $session->anomalies()->create($anomaly + [
                    'source' => PointageAnomaly::SOURCE_AUTO,
                    'resolved_at' => $anomaly['status'] === 'open' ? null : now()->subDay(),
                    'resolved_by' => $anomaly['status'] === 'open' ? null : $referent->getKey(),
                    'resolution_note' => $anomaly['resolution_note'] ?? null,
                ]);
            }
        }
    }
}

<?php

namespace Tests\Feature\Api;

use App\Models\Beneficiary;
use App\Models\PointageSession;
use App\Models\Tenant;
use App\Models\User;
use Carbon\CarbonImmutable;

/**
 * La liste des pointages est paginée et filtrée côté serveur : l'écranweb ne
 * doit plus plafonner à une première page silencieuse. Ces cas couvrent le
 * contrat du filtre (dates, employé, bénéficiaire, statut) et la pagination
 * `meta` au-delà d'une page.
 */
class PointageListFiltersTest extends ApiTestCase
{
    private User $employeeA;

    private User $employeeB;

    private Beneficiary $beneficiary;

    private Tenant $tenant;

    protected function setUp(): void
    {
        parent::setUp();

        $this->tenant = $this->tenant();
        $this->employeeA = $this->employee($this->tenant);
        $this->employeeB = $this->employee($this->tenant);
        $this->beneficiary = Beneficiary::create([
            'tenant_id' => $this->tenant->getKey(),
            'first_name' => 'Mariam',
            'last_name' => 'Saïd',
            'address' => 'Bandraboua',
        ]);
    }

    /**
     * @return list<PointageSession>
     */
    private function seedSessions(int $count, User $employee, string $status, ?string $beneficiaryId = null): array
    {
        $start = CarbonImmutable::parse('2026-09-01');
        $sessions = [];

        for ($i = 0; $i < $count; $i++) {
            $date = $start->addDays($i % 28)->toDateString();

            $sessions[] = PointageSession::create([
                'tenant_id' => $this->tenant->getKey(),
                'employee_id' => $employee->getKey(),
                'beneficiary_id' => $beneficiaryId,
                'employee_name' => 'Employé '.($employee->getKey() === $this->employeeA->getKey() ? 'A' : 'B'),
                'date' => $date,
                'arrival_time' => '08:00:00',
                'arrival_timestamp' => $date.' 08:00:00',
                'departure_time' => $status === 'completed' ? '12:00:00' : null,
                'departure_timestamp' => $status === 'completed' ? $date.' 12:00:00' : null,
                'status' => $status,
            ]);
        }

        return $sessions;
    }

    public function test_la_pagination_meta_couvre_tout_l_historique(): void
    {
        $this->seedSessions(55, $this->employeeA, 'completed');
        $this->seedSessions(5, $this->employeeB, 'in_progress');
        $admin = $this->tenantAdmin($this->tenant);

        $page1 = $this->actingAs($admin)->getJson('/api/pointages?per_page=25&page=1')
            ->assertOk()
            ->assertJsonPath('meta.total', 60)
            ->assertJsonPath('meta.last_page', 3)
            ->assertJsonCount(25, 'data');

        $this->actingAs($admin)->getJson('/api/pointages?per_page=25&page=3')
            ->assertOk()
            ->assertJsonPath('meta.page', 3)
            ->assertJsonCount(10, 'data');

        $idsPage1 = collect($page1->json('data'))->pluck('id')->all();
        $idsPage3 = $this->actingAs($admin)->getJson('/api/pointages?per_page=25&page=3')->json('data');
        $this->assertEmpty(array_intersect($idsPage1, collect($idsPage3)->pluck('id')->all()));
    }

    public function test_les_filtres_cherchent_dans_tout_l_historique(): void
    {
        $this->seedSessions(55, $this->employeeA, 'completed', $this->beneficiary->getKey());
        $this->seedSessions(5, $this->employeeB, 'in_progress');
        $admin = $this->tenantAdmin($this->tenant);

        $this->actingAs($admin)->getJson('/api/pointages?employee_id='.$this->employeeB->getKey())
            ->assertOk()
            ->assertJsonPath('meta.total', 5);

        $this->actingAs($admin)->getJson('/api/pointages?status=in_progress')
            ->assertOk()
            ->assertJsonPath('meta.total', 5);

        $this->actingAs($admin)->getJson('/api/pointages?beneficiary_id='.$this->beneficiary->getKey().'&per_page=200')
            ->assertOk()
            ->assertJsonPath('meta.total', 55);

        // Fenêtre des 7 premiers jours de septembre : pour les 55 lignes de
        // A (28 jours, 55 = 28 + 27), les jours 1..7 reviennent deux fois
        // (14 lignes) ; les 5 lignes de B tombent aussi dans la fenêtre.
        $this->actingAs($admin)->getJson('/api/pointages?du=2026-09-01&au=2026-09-07&per_page=200')
            ->assertOk()
            ->assertJsonPath('meta.total', 19);
    }
}

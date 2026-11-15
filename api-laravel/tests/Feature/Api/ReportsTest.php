<?php

namespace Tests\Feature\Api;

use App\Jobs\GenerateReportJob;
use App\Models\PointageSession;
use App\Models\ReportJob;
use App\Models\Tenant;
use App\Models\User;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\Storage;

/**
 * Rapports de pointages : rendu mensuel immédiat, demande asynchrone, suivi,
 * téléchargement et cloisonnement.
 */
class ReportsTest extends ApiTestCase
{
    private function pointage(Tenant $tenant, User $employee, string $date, string $arrival = '08:00:00', ?string $departure = '12:00:00'): PointageSession
    {
        return PointageSession::create([
            'tenant_id' => $tenant->getKey(),
            'employee_id' => $employee->getKey(),
            'employee_name' => 'Anrifia Maoulida',
            'date' => $date,
            'location' => 'Kaweni',
            'arrival_time' => $arrival,
            'arrival_timestamp' => $date.' '.$arrival,
            'arrival_beneficiary_name' => 'Mme Saïd',
            'departure_time' => $departure,
            'departure_timestamp' => $departure === null ? null : $date.' '.$departure,
            'status' => $departure === null ? 'in_progress' : 'completed',
        ]);
    }

    public function test_le_rapport_mensuel_est_rendu_en_pdf(): void
    {
        $tenant = $this->tenant();
        $employee = $this->employee($tenant);
        $this->pointage($tenant, $employee, '2026-08-03');

        $response = $this->actingAs($this->tenantAdmin($tenant))
            ->get('/api/tenant/reports/monthly?month=2026-08')
            ->assertOk()
            ->assertHeader('Content-Type', 'application/pdf');

        $this->assertStringContainsString(
            'attachment; filename="rapport-2026-08-',
            (string) $response->headers->get('Content-Disposition'),
        );

        // Un PDF commence par sa signature ; c'est ce qui distingue un document
        // d'un message d'erreur rendu par erreur avec le bon type MIME.
        $this->assertStringStartsWith('%PDF-', $response->getContent());
    }

    public function test_le_mois_est_obligatoire_et_verifie(): void
    {
        $tenant = $this->tenant();

        $this->actingAs($this->tenantAdmin($tenant))
            ->getJson('/api/tenant/reports/monthly?month=aout')
            ->assertStatus(422);
    }

    public function test_une_demande_est_mise_en_file_et_rend_de_quoi_la_suivre(): void
    {
        Bus::fake();

        $tenant = $this->tenant();

        $data = $this->actingAs($this->tenantAdmin($tenant))
            ->postJson('/api/tenant/reports', [
                'start_date' => '2026-08-01',
                'end_date' => '2026-08-31',
            ])
            ->assertStatus(202)
            ->json('data');

        $this->assertSame('pending', $data['status']);
        $this->assertDatabaseHas('report_jobs', [
            'id' => $data['job_id'],
            'tenant_id' => $tenant->getKey(),
            'status' => 'pending',
            'format' => 'pdf',
        ]);

        Bus::assertDispatched(
            GenerateReportJob::class,
            fn (GenerateReportJob $job) => $job->reportJobId === $data['job_id'],
        );
    }

    public function test_la_generation_produit_un_fichier_telechargeable(): void
    {
        Storage::fake('local');

        $tenant = $this->tenant();
        $employee = $this->employee($tenant);
        $this->pointage($tenant, $employee, '2026-08-03');
        $this->pointage($tenant, $employee, '2026-08-04', '09:00:00', null);

        $admin = $this->tenantAdmin($tenant);

        // La file est synchrone dans les tests : la demande est traitée dans
        // l'appel, ce qui laisse observer le résultat.
        $jobId = $this->actingAs($admin)
            ->postJson('/api/tenant/reports', [
                'start_date' => '2026-08-01',
                'end_date' => '2026-08-31',
            ])
            ->assertStatus(202)
            ->json('data.job_id');

        $status = $this->actingAs($admin)
            ->getJson("/api/tenant/reports/{$jobId}/status")
            ->assertOk()
            ->json('data');

        $this->assertSame('done', $status['status']);
        $this->assertSame(100, $status['progress']);
        $this->assertNull($status['error']);
        $this->assertGreaterThan(0, $status['result']['size_bytes']);
        $this->assertNotNull($status['result']['expires_at']);

        $file = ReportJob::query()->allTenants()->find($jobId);
        Storage::disk('local')->assertExists((string) $file->file_path);

        $download = $this->actingAs($admin)
            ->get("/api/tenant/reports/{$jobId}/download")
            ->assertOk()
            ->assertHeader('Content-Type', 'application/pdf');

        $this->assertStringStartsWith('%PDF-', $download->getContent());
    }

    public function test_une_signature_recueillie_est_reproduite_dans_le_pdf(): void
    {
        Storage::fake('local');

        $tenant = $this->tenant();
        $employee = $this->employee($tenant);

        // PNG 1x1 valide, la forme sous laquelle le mobile envoie une signature.
        $signature = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFAAH/q842iQAAAABJRU5ErkJggg==';

        $this->pointage($tenant, $employee, '2026-08-03')
            ->update(['arrival_employee_signature' => $signature]);

        $admin = $this->tenantAdmin($tenant);

        $jobId = $this->actingAs($admin)
            ->postJson('/api/tenant/reports', [
                'start_date' => '2026-08-01',
                'end_date' => '2026-08-31',
                'options' => ['include_signatures' => true],
            ])
            ->assertStatus(202)
            ->json('data.job_id');

        // Le rendu échouerait si l'image en data URL n'était pas décodée : rien
        // n'est joignable sur le réseau depuis la génération.
        $this->assertSame(
            'done',
            $this->actingAs($admin)->getJson("/api/tenant/reports/{$jobId}/status")->json('data.status'),
        );

        $this->actingAs($admin)
            ->get("/api/tenant/reports/{$jobId}/download")
            ->assertOk();
    }

    public function test_le_format_classeur_produit_un_xlsx(): void
    {
        Storage::fake('local');

        $tenant = $this->tenant();
        $employee = $this->employee($tenant);
        $this->pointage($tenant, $employee, '2026-08-03');

        $admin = $this->tenantAdmin($tenant);

        $jobId = $this->actingAs($admin)
            ->postJson('/api/tenant/reports', [
                'start_date' => '2026-08-01',
                'end_date' => '2026-08-31',
                'format' => 'xlsx',
            ])
            ->json('data.job_id');

        $download = $this->actingAs($admin)
            ->get("/api/tenant/reports/{$jobId}/download")
            ->assertOk()
            ->assertHeader(
                'Content-Type',
                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            );

        // Un xlsx est une archive zip : sa signature le dit.
        $this->assertStringStartsWith('PK', $download->getContent());
    }

    public function test_un_rapport_non_pret_refuse_le_telechargement(): void
    {
        $tenant = $this->tenant();

        $job = ReportJob::create([
            'tenant_id' => $tenant->getKey(),
            'type' => 'custom',
            'start_date' => '2026-08-01',
            'end_date' => '2026-08-31',
            'status' => ReportJob::STATUS_RUNNING,
            'progress' => 60,
        ]);

        $this->actingAs($this->tenantAdmin($tenant))
            ->getJson("/api/tenant/reports/{$job->getKey()}/download")
            ->assertStatus(409)
            ->assertJsonPath('error.code', 'JOB_NOT_READY');
    }

    public function test_un_rapport_echu_n_est_plus_telechargeable(): void
    {
        Storage::fake('local');

        $tenant = $this->tenant();

        $job = ReportJob::create([
            'tenant_id' => $tenant->getKey(),
            'type' => 'custom',
            'start_date' => '2026-08-01',
            'end_date' => '2026-08-31',
            'status' => ReportJob::STATUS_DONE,
            'progress' => 100,
            'file_path' => 'reports/x.pdf',
            'size_bytes' => 10,
            'expires_at' => now()->subHour(),
        ]);

        $this->actingAs($this->tenantAdmin($tenant))
            ->getJson("/api/tenant/reports/{$job->getKey()}/download")
            ->assertStatus(404)
            ->assertJsonPath('error.code', 'JOB_EXPIRED');
    }

    public function test_la_demande_d_un_autre_tenant_est_introuvable(): void
    {
        Bus::fake();

        $mine = $this->tenant('KD-MINE');
        $other = $this->tenant('KD-OTHER');

        $job = ReportJob::create([
            'tenant_id' => $other->getKey(),
            'type' => 'custom',
            'start_date' => '2026-08-01',
            'end_date' => '2026-08-31',
            'status' => ReportJob::STATUS_DONE,
            'progress' => 100,
            'file_path' => 'reports/x.pdf',
        ]);

        $this->actingAs($this->tenantAdmin($mine))
            ->getJson("/api/tenant/reports/{$job->getKey()}/status")
            ->assertStatus(404)
            ->assertJsonPath('error.code', 'JOB_NOT_FOUND');
    }

    public function test_un_employe_designe_hors_du_tenant_est_refuse(): void
    {
        Bus::fake();

        $mine = $this->tenant('KD-MINE');
        $other = $this->tenant('KD-OTHER');
        $stranger = $this->employee($other);

        $this->actingAs($this->tenantAdmin($mine))
            ->postJson('/api/tenant/reports', [
                'start_date' => '2026-08-01',
                'end_date' => '2026-08-31',
                'employee_ids' => [$stranger->getKey()],
            ])
            ->assertStatus(422)
            ->assertJsonPath('error.code', 'UNKNOWN_EMPLOYEES');
    }

    public function test_une_plage_inversee_est_refusee(): void
    {
        Bus::fake();

        $tenant = $this->tenant();

        $this->actingAs($this->tenantAdmin($tenant))
            ->postJson('/api/tenant/reports', [
                'start_date' => '2026-08-31',
                'end_date' => '2026-08-01',
            ])
            ->assertStatus(422)
            ->assertJsonPath('error.code', 'INVALID_PERIOD');
    }

    public function test_une_plage_demesuree_est_refusee(): void
    {
        Bus::fake();

        $tenant = $this->tenant();

        $this->actingAs($this->tenantAdmin($tenant))
            ->postJson('/api/tenant/reports', [
                'start_date' => '2020-01-01',
                'end_date' => '2026-12-31',
            ])
            ->assertStatus(422)
            ->assertJsonPath('error.code', 'PERIOD_TOO_LONG');
    }

    public function test_un_employe_ne_genere_pas_de_rapport(): void
    {
        $tenant = $this->tenant();

        $this->actingAs($this->employee($tenant))
            ->getJson('/api/tenant/reports/monthly?month=2026-08')
            ->assertForbidden();

        $this->actingAs($this->employee($tenant))
            ->postJson('/api/tenant/reports', [
                'start_date' => '2026-08-01',
                'end_date' => '2026-08-31',
            ])
            ->assertForbidden();
    }

    public function test_le_rapport_ne_contient_que_les_pointages_du_tenant(): void
    {
        Storage::fake('local');

        $mine = $this->tenant('KD-MINE');
        $other = $this->tenant('KD-OTHER');

        $this->pointage($mine, $this->employee($mine), '2026-08-03');

        $intruder = $this->employee($other);
        $session = $this->pointage($other, $intruder, '2026-08-04');
        $session->update(['employee_name' => 'Zoubeir Intrus']);

        $admin = $this->tenantAdmin($mine);

        $jobId = $this->actingAs($admin)
            ->postJson('/api/tenant/reports', [
                'start_date' => '2026-08-01',
                'end_date' => '2026-08-31',
                'format' => 'xlsx',
            ])
            ->json('data.job_id');

        $path = (string) ReportJob::query()->allTenants()->find($jobId)->file_path;
        $bytes = Storage::disk('local')->get($path);

        $sheet = $this->firstSheet($bytes);

        $this->assertStringContainsString('Anrifia Maoulida', $sheet);
        $this->assertStringNotContainsString('Zoubeir Intrus', $sheet);
    }

    public function test_la_purge_libere_les_demandes_perdues_et_supprime_les_fichiers_echus(): void
    {
        Storage::fake('local');

        $tenant = $this->tenant();

        $lost = ReportJob::create([
            'tenant_id' => $tenant->getKey(),
            'type' => 'custom',
            'start_date' => '2026-08-01',
            'end_date' => '2026-08-31',
            'status' => ReportJob::STATUS_RUNNING,
            'progress' => 10,
        ]);

        // Une demande qui n'a pas bougé depuis longtemps : aucun worker ne la
        // traite plus.
        $lost->forceFill(['updated_at' => now()->subHours(3)])->saveQuietly();

        Storage::disk('local')->put('reports/expired.pdf', 'contenu');

        $expired = ReportJob::create([
            'tenant_id' => $tenant->getKey(),
            'type' => 'custom',
            'start_date' => '2026-07-01',
            'end_date' => '2026-07-31',
            'status' => ReportJob::STATUS_DONE,
            'progress' => 100,
            'file_path' => 'reports/expired.pdf',
            'size_bytes' => 7,
            'expires_at' => now()->subDay(),
        ]);

        $this->artisan('reports:purge')->assertSuccessful();

        $this->assertSame(ReportJob::STATUS_FAILED, $lost->fresh()->status);
        $this->assertNotNull($lost->fresh()->error);

        Storage::disk('local')->assertMissing('reports/expired.pdf');
        $this->assertNull($expired->fresh()->file_path);
    }

    /**
     * Lit la première feuille d'un classeur reçu en mémoire.
     */
    private function firstSheet(string $bytes): string
    {
        $path = tempnam(sys_get_temp_dir(), 'report-test-').'.xlsx';
        file_put_contents($path, $bytes);

        $zip = new \ZipArchive;
        $this->assertTrue($zip->open($path) === true);
        $sheet = (string) $zip->getFromName('xl/worksheets/sheet1.xml');
        $zip->close();
        @unlink($path);

        return $sheet;
    }
}

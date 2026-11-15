<?php

namespace App\Services\Payroll;

use App\Exceptions\Domain\Conflict;
use App\Exceptions\Domain\NotFound;
use App\Models\PayrollLine;
use App\Models\PayrollPeriod;
use App\Models\PointageSession;
use App\Models\Role;
use App\Models\Tenant;
use App\Models\TenantPayrollFile;
use App\Models\User;
use App\Services\Payroll\Allocation\AllocationEngine;
use App\Services\Payroll\Allocation\Holidays;
use App\Services\Payroll\Allocation\Intervention;
use App\Support\Context;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;

/**
 * Ventilation des pointages en rubriques de paie.
 *
 * Ce service porte les entrées-sorties ; le calcul lui-même est dans
 * AllocationEngine, pur et testable sans base. La génération fige le résultat
 * dans payroll_lines et reste idempotente : la relancer sur une période produit
 * exactement le même état.
 */
class AllocationService
{
    public function __construct(private readonly AllocationEngine $engine) {}

    /**
     * Aperçu de la ventilation, sans rien écrire.
     *
     * @return array<string, mixed>
     */
    public function preview(Context $context, string $period, ?string $employeeId = null): array
    {
        $tenantId = $context->tenantForWrite();
        $tenant = Tenant::query()->findOrFail($tenantId);
        $employees = $this->employees($tenantId, $employeeId);

        $allocations = [];

        foreach ($employees as $employee) {
            $allocations[] = $this->allocateEmployee($tenant, $employee, $period);
        }

        return [
            'period' => $period,
            'night_window' => [
                'start' => $this->minutesToTime($this->nightStart($tenant)),
                'end' => $this->minutesToTime($this->nightEnd($tenant)),
            ],
            'employees' => $allocations,
        ];
    }

    /**
     * Fige la ventilation dans payroll_lines.
     *
     * Les lignes sont remplacées pour chaque employé traité : une rubrique qui
     * ne sort plus du calcul doit disparaître, sinon une correction de pointage
     * laisserait une ligne fantôme.
     *
     * @return array<string, mixed>
     */
    public function generate(Context $context, string $period, ?string $employeeId = null): array
    {
        $tenantId = $context->tenantForWrite();

        $this->requireOpenPeriod($tenantId, $period);

        $tenant = Tenant::query()->findOrFail($tenantId);
        $employees = $this->employees($tenantId, $employeeId);
        $files = TenantPayrollFile::query()->withoutGlobalScope('tenant')
            ->where('tenant_id', $tenantId)
            ->get(['number', 'establishments']);

        $written = 0;
        $removed = 0;

        DB::transaction(function () use ($tenant, $tenantId, $employees, $period, $files, &$written, &$removed) {
            foreach ($employees as $employee) {
                $allocation = $this->allocateEmployee($tenant, $employee, $period);
                $codes = array_column($allocation['elements'], 'code');

                // Les rubriques qui ne sortent plus du calcul sont retirées.
                $removed += PayrollLine::query()->withoutGlobalScope('tenant')
                    ->where('tenant_id', $tenantId)
                    ->where('employee_id', $employee->getKey())
                    ->where('period', $period)
                    ->when($codes !== [], fn ($query) => $query->whereNotIn('canonical_code', $codes))
                    ->delete();

                foreach ($allocation['elements'] as $element) {
                    PayrollLine::query()->withoutGlobalScope('tenant')->updateOrCreate(
                        [
                            'tenant_id' => $tenantId,
                            'employee_id' => $employee->getKey(),
                            'period' => $period,
                            'canonical_code' => $element['code'],
                        ],
                        [
                            'quantity_minutes' => $element['minutes'],
                            'unit' => $element['unit'],
                            // Champs dénormalisés figés au moment de la génération.
                            'payroll_number' => $employee->payroll_number,
                            'establishment' => $employee->payroll_establishment,
                            'payroll_file' => $this->resolveFile($files, $employee->payroll_establishment),
                            'generated_at' => now(),
                        ],
                    );

                    $written++;
                }
            }
        });

        return [
            'period' => $period,
            'employees' => count($employees),
            'lines_written' => $written,
            'lines_removed' => $removed,
        ];
    }

    /**
     * Ventile un employé sur une période.
     *
     * @return array<string, mixed>
     */
    private function allocateEmployee(Tenant $tenant, User $employee, string $period): array
    {
        [$interventions, $ignored] = $this->interventions($tenant, $employee, $period);

        $years = [(int) substr($period, 0, 4)];

        foreach ($interventions as $intervention) {
            $years[] = (int) substr($intervention->date, 0, 4);
            $years[] = (int) substr($intervention->date, 0, 4) + 1;
        }

        $result = $this->engine->allocate($interventions, [
            'night_start' => $this->nightStart($tenant),
            'night_end' => $this->nightEnd($tenant),
            'holidays' => Holidays::forYears($years),
            'quota_minutes' => $employee->payroll_quota_minutes,
            'quota_period' => $employee->payroll_quota_period,
            'contract_type' => $employee->payroll_contract_type,
            'max_travel_gap' => (int) config('payroll.max_travel_gap_minutes'),
            'target_month' => $period,
        ]);

        return [
            'employee_id' => $employee->getKey(),
            'employee_name' => $employee->full_name,
            'payroll_number' => $employee->payroll_number,
            'elements' => $result['elements'],
            'meta' => $result['meta'] + ['ignored_pointages' => $ignored],
        ];
    }

    /**
     * Vacations ventilables d'un employé, et le nombre de pointages écartés.
     *
     * La fenêtre de chargement dépasse le mois de quelques jours : il faut les
     * vacations de fin de mois précédent qui franchissent minuit, et les semaines
     * ISO complètes pour le quota hebdomadaire. Le moteur filtre ensuite au mois.
     *
     * @return array{list<Intervention>, int}
     */
    private function interventions(Tenant $tenant, User $employee, string $period): array
    {
        $margin = (int) config('payroll.loading_margin_days');
        $first = $period.'-01';
        $from = date('Y-m-d', strtotime($first." -{$margin} days"));
        $to = date('Y-m-d', strtotime(date('Y-m-t', strtotime($first))." +{$margin} days"));
        $maxVacation = (int) config('payroll.max_vacation_minutes');

        $pointages = PointageSession::query()->withoutGlobalScope('tenant')
            ->where('tenant_id', $tenant->getKey())
            ->where('employee_id', $employee->getKey())
            ->where('status', 'completed')
            ->whereBetween('date', [$from, $to])
            ->get(['id', 'date', 'arrival_time', 'departure_time']);

        $interventions = [];
        $ignored = 0;

        foreach ($pointages as $pointage) {
            if ($pointage->arrival_time === null || $pointage->departure_time === null) {
                $ignored++;

                continue;
            }

            $intervention = new Intervention(
                (string) $pointage->getKey(),
                $pointage->date->toDateString(),
                $this->timeToMinutes((string) $pointage->arrival_time),
                $this->timeToMinutes((string) $pointage->departure_time),
            );

            $minutes = $intervention->minutes();

            // Durée nulle ou aberrante : presque toujours une inversion de saisie
            // entre arrivée et départ. On l'écarte et on le signale plutôt que de
            // ventiler une paie fausse.
            if ($minutes <= 0 || $minutes > $maxVacation) {
                $ignored++;

                continue;
            }

            $interventions[] = $intervention;
        }

        return [$interventions, $ignored];
    }

    /**
     * @return list<User>
     */
    private function employees(string $tenantId, ?string $employeeId): array
    {
        $query = User::query()->where('tenant_id', $tenantId);

        if ($employeeId !== null) {
            $employee = $query->find($employeeId);

            if ($employee === null) {
                throw new NotFound('EMPLOYEE_NOT_FOUND', 'Cet employé est introuvable dans ce tenant.');
            }

            return [$employee];
        }

        return $query->where('role', Role::EMPLOYEE)->orderBy('last_name')->get()->all();
    }

    private function requireOpenPeriod(string $tenantId, string $period): void
    {
        $status = PayrollPeriod::query()->withoutGlobalScope('tenant')
            ->where('tenant_id', $tenantId)
            ->where('period', $period)
            ->first();

        if ($status?->isClosed()) {
            throw new Conflict(
                'PERIOD_CLOSED',
                "La période {$period} est fermée, ses lignes de paie sont figées.",
            );
        }
    }

    /**
     * Numéro du dossier de paie dont les établissements contiennent celui de
     * l'employé. Absent, c'est un avertissement, jamais un blocage.
     *
     * @param  Collection<int, TenantPayrollFile>  $files
     */
    private function resolveFile($files, ?string $establishment): ?string
    {
        if ($establishment === null || $establishment === '') {
            return null;
        }

        foreach ($files as $file) {
            if (in_array($establishment, $file->establishments ?? [], true)) {
                return $file->number;
            }
        }

        return null;
    }

    private function nightStart(Tenant $tenant): int
    {
        return $tenant->payroll_night_start === null
            ? AllocationEngine::DEFAULT_NIGHT_START
            : $this->timeToMinutes((string) $tenant->payroll_night_start);
    }

    private function nightEnd(Tenant $tenant): int
    {
        return $tenant->payroll_night_end === null
            ? AllocationEngine::DEFAULT_NIGHT_END
            : $this->timeToMinutes((string) $tenant->payroll_night_end);
    }

    private function timeToMinutes(string $time): int
    {
        [$hours, $minutes] = array_pad(array_map('intval', explode(':', $time)), 2, 0);

        return $hours * 60 + $minutes;
    }

    private function minutesToTime(int $minutes): string
    {
        return sprintf('%02d:%02d', intdiv($minutes, 60), $minutes % 60);
    }
}

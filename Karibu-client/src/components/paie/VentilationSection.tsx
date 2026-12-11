import { useState } from "react";
import { Play, Sparkles } from "lucide-react";
import { fullName } from "@/lib/utils";
import { useSafePayrollAllocationPreview, useSafeTeamMembers } from "@/api/hooks/safe-hooks";
import { useGeneratePayrollAllocation } from "@/api/hooks/mutations";
import { SectionHeader, formatMinutes, formatPeriod, currentPeriod, inputClass } from "./shared";

/**
 * Ventilation des pointages en rubriques de paie : aperçu puis figeage.
 */
export function VentilationSection({ onGenerated }: { onGenerated: () => void }) {
  const [period, setPeriod] = useState(currentPeriod());
  const [employeeId, setEmployeeId] = useState("");
  const [notice, setNotice] = useState("");

  const { data: teamData } = useSafeTeamMembers({ page: 1, per_page: 100 });
  const employees = (teamData?.data ?? []).filter((member) => member.role === "employee");

  const preview = useSafePayrollAllocationPreview(period, employeeId || undefined);
  const generateMutation = useGeneratePayrollAllocation();

  const handlePreview = async () => {
    setNotice("");
    await preview.execute();
  };

  const handleGenerate = async () => {
    try {
      const result = await generateMutation.execute({
        period,
        ...(employeeId ? { employee_id: employeeId } : {}),
      });
      setNotice(
        `Ventilation générée pour ${formatPeriod(period)} : ${result.lines_written} ligne(s) écrite(s)` +
          (result.lines_removed > 0 ? `, ${result.lines_removed} retirée(s).` : "."),
      );
      onGenerated();
    } catch (error) {
      setNotice(error instanceof Error ? error.message : "La génération a échoué.");
    }
  };

  const allocation = preview.data;

  return (
    <section className="flex flex-col gap-lg">
      <SectionHeader
        title="Ventilation des pointages"
        description="Vérifiez la ventilation des pointages en rubriques de paie, puis figez les lignes du mois."
      />

      <div className="flex flex-col gap-sm rounded-xl bg-surface-container-lowest p-md shadow-sm md:flex-row md:items-end">
        <label className="flex flex-1 flex-col gap-xs">
          <span className="text-caption text-on-surface-variant">Période</span>
          <input
            className={inputClass}
            type="month"
            value={period}
            onChange={(event) => setPeriod(event.target.value)}
          />
        </label>
        <label className="flex flex-1 flex-col gap-xs">
          <span className="text-caption text-on-surface-variant">Employé (optionnel)</span>
          <select
            className={inputClass}
            value={employeeId}
            onChange={(event) => setEmployeeId(event.target.value)}
          >
            <option value="">Tous les employés</option>
            {employees.map((employee) => (
              <option key={employee.id} value={employee.id}>
                {fullName(employee)}
              </option>
            ))}
          </select>
        </label>
        <button
          className="flex items-center justify-center gap-xs rounded-full bg-surface-container-high px-lg py-sm text-label-md text-on-surface"
          disabled={preview.status === "pending"}
          onClick={handlePreview}
          type="button"
        >
          <Play className="size-4" />
          {preview.status === "pending" ? "Calcul…" : "Aperçu"}
        </button>
        <button
          className="flex items-center justify-center gap-xs rounded-full bg-primary px-lg py-sm text-on-primary"
          disabled={generateMutation.status === "pending"}
          onClick={handleGenerate}
          type="button"
        >
          <Sparkles className="size-4" />
          {generateMutation.status === "pending" ? "Génération…" : "Générer les lignes"}
        </button>
      </div>

      {notice && (
        <div className="rounded-lg bg-secondary-fixed/30 px-md py-sm text-on-surface">{notice}</div>
      )}

      {allocation && (
        <div className="overflow-hidden rounded-xl bg-surface-container-lowest shadow-sm">
          <div className="border-b border-outline-variant/20 px-md py-md">
            <h3 className="font-headline-md text-headline-md text-on-surface">
              Aperçu — {formatPeriod(allocation.period)}
            </h3>
            <p className="mt-xs text-caption text-on-surface-variant">
              Fenêtre de nuit : {allocation.night_window.start} – {allocation.night_window.end}
            </p>
          </div>
          {allocation.employees.length === 0 ? (
            <div className="p-xl text-center text-body-md text-on-surface-variant">
              Aucun employé à ventiler sur cette période.
            </div>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-left">
                <thead className="bg-surface-container-low">
                  <tr>
                    {["Employé", "Matricule", "Rubriques", "Pointages écartés"].map((heading) => (
                      <th
                        className="px-md py-sm font-label-md text-on-surface-variant"
                        key={heading}
                      >
                        {heading}
                      </th>
                    ))}
                  </tr>
                </thead>
                <tbody>
                  {allocation.employees.map((employee) => (
                    <tr className="border-t border-outline-variant/20" key={employee.employee_id}>
                      <td className="px-md py-md font-headline-md text-on-surface">
                        {employee.employee_name}
                      </td>
                      <td className="px-md py-md text-on-surface-variant">
                        {employee.payroll_number ?? "-"}
                      </td>
                      <td className="px-md py-md">
                        {employee.elements.length === 0 ? (
                          <span className="text-on-surface-variant">Aucune rubrique</span>
                        ) : (
                          <ul className="flex flex-wrap gap-xs">
                            {employee.elements.map((element) => (
                              <li
                                className="rounded-full bg-primary-fixed px-sm py-xs text-caption text-on-primary-fixed"
                                key={element.code}
                              >
                                {element.code} · {formatMinutes(element.minutes)}
                              </li>
                            ))}
                          </ul>
                        )}
                      </td>
                      <td className="px-md py-md text-on-surface-variant">
                        {employee.meta.ignored_pointages ?? 0}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </div>
      )}
    </section>
  );
}

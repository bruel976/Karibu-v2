import { useEffect, useMemo, useState, type FormEvent } from "react";
import { Pencil, Plus, Trash2 } from "lucide-react";
import { fullName } from "@/lib/utils";
import { useSafePayrollLines, useSafeTeamMembers } from "@/api/hooks/safe-hooks";
import {
  useCreatePayrollLine,
  useUpdatePayrollLine,
  useDeletePayrollLine,
} from "@/api/hooks/mutations";
import type { PayrollLine } from "@/api/types";
import {
  SectionHeader,
  FormModal,
  formatMinutes,
  formatPeriod,
  currentPeriod,
  readString,
  readNumber,
  inputClass,
} from "./shared";

type LineForm = {
  employeeId: string;
  period: string;
  canonicalCode: string;
  quantityMinutes: string;
  unit: string;
  payrollNumber: string;
  payrollFile: string;
  establishment: string;
};

const EMPTY_FORM: LineForm = {
  employeeId: "",
  period: currentPeriod(),
  canonicalCode: "",
  quantityMinutes: "",
  unit: "HEURE",
  payrollNumber: "",
  payrollFile: "",
  establishment: "",
};

/**
 * Lignes de paie figées : consultation, saisie manuelle et ajustements.
 */
export function PayrollLinesSection({ refreshKey }: { refreshKey: number }) {
  const [filters, setFilters] = useState({ period: "", employeeId: "", code: "" });
  const [isOpen, setIsOpen] = useState(false);
  const [editing, setEditing] = useState<PayrollLine | null>(null);
  const [form, setForm] = useState<LineForm>(EMPTY_FORM);
  const [notice, setNotice] = useState("");

  const {
    data,
    status,
    isUsingFallback,
    execute: refetch,
  } = useSafePayrollLines({
    page: 1,
    per_page: 100,
  });
  const { data: teamData } = useSafeTeamMembers({ page: 1, per_page: 100 });

  const createMutation = useCreatePayrollLine();
  const updateMutation = useUpdatePayrollLine();
  const deleteMutation = useDeletePayrollLine();

  const employees = useMemo(() => {
    const members = teamData?.data ?? [];
    return new Map(members.map((member) => [member.id, fullName(member)]));
  }, [teamData]);

  useEffect(() => {
    if (!notice) return;
    const timer = setTimeout(() => setNotice(""), 5000);
    return () => clearTimeout(timer);
  }, [notice]);

  useEffect(() => {
    void refetch();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [refreshKey]);

  const lines = useMemo(() => data?.data ?? [], [data]);

  const filtered = useMemo(
    () =>
      lines.filter((line) => {
        const matchesPeriod = !filters.period || line.period === filters.period;
        const matchesEmployee = !filters.employeeId || line.employee_id === filters.employeeId;
        const matchesCode =
          !filters.code || line.canonical_code.toLowerCase().includes(filters.code.toLowerCase());
        return matchesPeriod && matchesEmployee && matchesCode;
      }),
    [filters, lines],
  );

  const employeeOptions = (teamData?.data ?? []).filter((member) => member.role === "employee");

  const openForm = (line?: PayrollLine) => {
    setEditing(line ?? null);
    setForm(
      line
        ? {
            employeeId: line.employee_id,
            period: line.period,
            canonicalCode: line.canonical_code,
            quantityMinutes: String(line.quantity_minutes),
            unit: line.unit,
            payrollNumber: readString(line.payroll_number),
            payrollFile: readString(line.payroll_file),
            establishment: readString(line.establishment),
          }
        : EMPTY_FORM,
    );
    setIsOpen(true);
  };

  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    const payload = {
      employee_id: form.employeeId,
      period: form.period,
      canonical_code: form.canonicalCode.trim().toUpperCase(),
      quantity_minutes: Math.max(0, Math.round(Number(form.quantityMinutes) || 0)),
      unit: form.unit.trim() || "HEURE",
      payroll_number: form.payrollNumber.trim() || null,
      payroll_file: form.payrollFile.trim() || null,
      establishment: form.establishment.trim() || null,
    };
    try {
      if (editing) {
        await updateMutation.execute(editing.id, payload);
        setNotice("Ligne de paie modifiée.");
      } else {
        await createMutation.execute(payload);
        setNotice("Ligne de paie ajoutée.");
      }
      setIsOpen(false);
      void refetch();
    } catch (error) {
      setNotice(error instanceof Error ? error.message : "L'enregistrement a échoué.");
    }
  };

  const handleDelete = async (line: PayrollLine) => {
    if (!window.confirm("Supprimer cette ligne de paie ?")) return;
    try {
      await deleteMutation.execute(line.id);
      setNotice("Ligne supprimée.");
      void refetch();
    } catch (error) {
      setNotice(error instanceof Error ? error.message : "La suppression a échoué.");
    }
  };

  const isLoading =
    status === "pending" ||
    createMutation.status === "pending" ||
    updateMutation.status === "pending" ||
    deleteMutation.status === "pending";

  return (
    <section className="flex flex-col gap-lg">
      <SectionHeader
        title="Lignes de paie"
        description="Lignes figées prêtes à exporter vers votre logiciel de paie."
        action={
          <button
            className="flex items-center gap-xs rounded-full bg-primary px-lg py-sm text-on-primary"
            onClick={() => openForm()}
            type="button"
          >
            <Plus className="size-5" /> Ajouter une ligne
          </button>
        }
      />

      {isUsingFallback && (
        <div className="rounded-xl bg-warning-container p-md text-body-md text-on-warning-container">
          Mode démonstration : les données affichées sont temporaires car l'API n'est pas joignable.
        </div>
      )}

      {notice && (
        <div className="rounded-lg bg-secondary-fixed/30 px-md py-sm text-on-surface">{notice}</div>
      )}

      <div className="flex flex-col gap-sm rounded-xl bg-surface-container-lowest p-md shadow-sm md:flex-row md:items-end">
        <label className="flex flex-1 flex-col gap-xs">
          <span className="text-caption text-on-surface-variant">Période</span>
          <input
            className={inputClass}
            type="month"
            value={filters.period}
            onChange={(event) => setFilters({ ...filters, period: event.target.value })}
          />
        </label>
        <label className="flex flex-1 flex-col gap-xs">
          <span className="text-caption text-on-surface-variant">Employé</span>
          <select
            className={inputClass}
            value={filters.employeeId}
            onChange={(event) => setFilters({ ...filters, employeeId: event.target.value })}
          >
            <option value="">Tous</option>
            {employeeOptions.map((employee) => (
              <option key={employee.id} value={employee.id}>
                {fullName(employee)}
              </option>
            ))}
          </select>
        </label>
        <label className="flex flex-1 flex-col gap-xs">
          <span className="text-caption text-on-surface-variant">Rubrique</span>
          <input
            className={inputClass}
            placeholder="ex. H_NORM"
            value={filters.code}
            onChange={(event) => setFilters({ ...filters, code: event.target.value })}
          />
        </label>
      </div>

      <div className="overflow-hidden rounded-xl bg-surface-container-lowest shadow-sm">
        {isLoading && lines.length === 0 ? (
          <div className="p-xl text-center text-body-md text-on-surface-variant">
            Chargement des lignes…
          </div>
        ) : filtered.length === 0 ? (
          <div className="p-xl text-center text-body-md text-on-surface-variant">
            Aucune ligne de paie. Lancez une ventilation ou ajoutez une ligne manuellement.
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left">
              <thead className="bg-surface-container-low">
                <tr>
                  {[
                    "Employé",
                    "Période",
                    "Rubrique",
                    "Quantité",
                    "Matricule",
                    "Dossier",
                    "Établissement",
                    "",
                  ].map((heading) => (
                    <th className="px-md py-sm font-label-md text-on-surface-variant" key={heading}>
                      {heading}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {filtered.map((line) => (
                  <tr className="border-t border-outline-variant/20" key={line.id}>
                    <td className="px-md py-md font-headline-md text-on-surface">
                      {employees.get(line.employee_id) ?? line.employee_id}
                    </td>
                    <td className="px-md py-md text-on-surface-variant">
                      {formatPeriod(line.period)}
                    </td>
                    <td className="px-md py-md">
                      <span className="rounded-full bg-primary-fixed px-sm py-xs text-caption text-on-primary-fixed">
                        {line.canonical_code}
                      </span>
                    </td>
                    <td className="px-md py-md text-on-surface-variant">
                      {formatMinutes(readNumber(line.quantity_minutes))}
                    </td>
                    <td className="px-md py-md text-on-surface-variant">
                      {readString(line.payroll_number) || "-"}
                    </td>
                    <td className="px-md py-md text-on-surface-variant">
                      {readString(line.payroll_file) || "-"}
                    </td>
                    <td className="px-md py-md text-on-surface-variant">
                      {readString(line.establishment) || "-"}
                    </td>
                    <td className="whitespace-nowrap px-md py-md text-right">
                      <button
                        aria-label="Modifier la ligne"
                        className="rounded-full p-xs text-on-surface-variant hover:bg-surface-container-high hover:text-primary"
                        onClick={() => openForm(line)}
                        title="Modifier"
                        type="button"
                      >
                        <Pencil className="size-5" />
                      </button>
                      <button
                        aria-label="Supprimer la ligne"
                        className="rounded-full p-xs text-error hover:bg-error-container"
                        onClick={() => handleDelete(line)}
                        title="Supprimer"
                        type="button"
                      >
                        <Trash2 className="size-5" />
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>

      {isOpen && (
        <FormModal
          title={editing ? "Modifier la ligne de paie" : "Ajouter une ligne de paie"}
          subtitle="La quantité est exprimée en minutes, figée au moment de l'écriture."
          onClose={() => setIsOpen(false)}
        >
          <form className="grid gap-md md:grid-cols-2" onSubmit={submit}>
            <label className="flex flex-col gap-xs">
              <span>Employé</span>
              <select
                className={inputClass}
                required
                value={form.employeeId}
                onChange={(event) => setForm({ ...form, employeeId: event.target.value })}
              >
                <option value="">Sélectionner…</option>
                {employeeOptions.map((employee) => (
                  <option key={employee.id} value={employee.id}>
                    {fullName(employee)}
                  </option>
                ))}
              </select>
            </label>
            <label className="flex flex-col gap-xs">
              <span>Période</span>
              <input
                className={inputClass}
                required
                type="month"
                value={form.period}
                onChange={(event) => setForm({ ...form, period: event.target.value })}
              />
            </label>
            <label className="flex flex-col gap-xs">
              <span>Rubrique (code canonique)</span>
              <input
                className={inputClass}
                maxLength={50}
                placeholder="ex. H_NORM"
                required
                value={form.canonicalCode}
                onChange={(event) => setForm({ ...form, canonicalCode: event.target.value })}
              />
            </label>
            <label className="flex flex-col gap-xs">
              <span>Quantité (minutes)</span>
              <input
                className={inputClass}
                min={0}
                required
                type="number"
                value={form.quantityMinutes}
                onChange={(event) => setForm({ ...form, quantityMinutes: event.target.value })}
              />
            </label>
            <label className="flex flex-col gap-xs">
              <span>Unité</span>
              <input
                className={inputClass}
                maxLength={30}
                value={form.unit}
                onChange={(event) => setForm({ ...form, unit: event.target.value })}
              />
            </label>
            <label className="flex flex-col gap-xs">
              <span>Matricule</span>
              <input
                className={inputClass}
                maxLength={50}
                value={form.payrollNumber}
                onChange={(event) => setForm({ ...form, payrollNumber: event.target.value })}
              />
            </label>
            <label className="flex flex-col gap-xs">
              <span>Dossier de paie</span>
              <input
                className={inputClass}
                maxLength={50}
                value={form.payrollFile}
                onChange={(event) => setForm({ ...form, payrollFile: event.target.value })}
              />
            </label>
            <label className="flex flex-col gap-xs">
              <span>Établissement</span>
              <input
                className={inputClass}
                maxLength={120}
                value={form.establishment}
                onChange={(event) => setForm({ ...form, establishment: event.target.value })}
              />
            </label>
            <div className="flex justify-end gap-sm md:col-span-2">
              <button
                className="rounded-full bg-surface-container-high px-lg py-sm text-label-md text-on-surface"
                onClick={() => setIsOpen(false)}
                type="button"
              >
                Annuler
              </button>
              <button className="rounded-full bg-primary px-lg py-sm text-on-primary" type="submit">
                Enregistrer
              </button>
            </div>
          </form>
        </FormModal>
      )}
    </section>
  );
}

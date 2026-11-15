import { useEffect, useMemo, useState, type FormEvent } from "react";
import { Pencil, Plus, Trash2 } from "lucide-react";
import { useSafePayrollItems, useSafePayrollMappings } from "@/api/hooks/safe-hooks";
import {
  useCreatePayrollMapping,
  useUpdatePayrollMapping,
  useDeletePayrollMapping,
} from "@/api/hooks/mutations";
import { TARGET_SOFTWARES } from "@/api/types";
import type { PayrollItemMapping } from "@/api/types";
import { SectionHeader, FormModal, TARGET_SOFTWARE_LABELS, inputClass } from "./shared";

type MappingForm = {
  payrollItemId: string;
  targetSoftware: string;
  targetCode: string;
};

const EMPTY_FORM: MappingForm = { payrollItemId: "", targetSoftware: "generic", targetCode: "" };

/**
 * Correspondances entre les rubriques du tenant et les codes du logiciel
 * de paie cible (Sage 100, Silae…).
 */
export function MappingsSection() {
  const [softwareFilter, setSoftwareFilter] = useState("");
  const [isOpen, setIsOpen] = useState(false);
  const [editing, setEditing] = useState<PayrollItemMapping | null>(null);
  const [form, setForm] = useState<MappingForm>(EMPTY_FORM);
  const [notice, setNotice] = useState("");

  const {
    data: mappingsData,
    status,
    isUsingFallback,
    execute: refetch,
  } = useSafePayrollMappings({ page: 1, per_page: 100 });
  const { data: itemsData } = useSafePayrollItems({ page: 1, per_page: 100 });

  const createMutation = useCreatePayrollMapping();
  const updateMutation = useUpdatePayrollMapping();
  const deleteMutation = useDeletePayrollMapping();

  const items = useMemo(() => {
    const list = itemsData?.data ?? [];
    return {
      byId: new Map(list.map((item) => [item.id, item])),
      options: list.filter((item) => item.is_active !== false),
    };
  }, [itemsData]);

  useEffect(() => {
    if (!notice) return;
    const timer = setTimeout(() => setNotice(""), 5000);
    return () => clearTimeout(timer);
  }, [notice]);

  const mappings = mappingsData?.data ?? [];

  const filtered = useMemo(
    () =>
      mappings.filter((mapping) => !softwareFilter || mapping.target_software === softwareFilter),
    [mappings, softwareFilter],
  );

  const openForm = (mapping?: PayrollItemMapping) => {
    setEditing(mapping ?? null);
    setForm(
      mapping
        ? {
            payrollItemId: mapping.payroll_item_id,
            targetSoftware: mapping.target_software,
            targetCode: mapping.target_code,
          }
        : EMPTY_FORM,
    );
    setIsOpen(true);
  };

  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    const payload = {
      payroll_item_id: form.payrollItemId,
      target_software: form.targetSoftware,
      target_code: form.targetCode.trim(),
    };
    try {
      if (editing) {
        await updateMutation.execute(editing.id, payload);
        setNotice("Mapping modifié.");
      } else {
        await createMutation.execute(payload);
        setNotice("Mapping ajouté.");
      }
      setIsOpen(false);
      void refetch();
    } catch (error) {
      setNotice(error instanceof Error ? error.message : "L'enregistrement a échoué.");
    }
  };

  const handleDelete = async (mapping: PayrollItemMapping) => {
    const itemLabel = items.byId.get(mapping.payroll_item_id)?.code ?? mapping.payroll_item_id;
    if (!window.confirm(`Supprimer le mapping ${itemLabel} → ${mapping.target_code} ?`)) return;
    try {
      await deleteMutation.execute(mapping.id);
      setNotice("Mapping supprimé.");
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
        title="Mappings logiciel de paie"
        description="Correspondance de chaque rubrique avec le code attendu par votre logiciel cible."
        action={
          <button
            className="flex items-center gap-xs rounded-full bg-primary px-lg py-sm text-on-primary"
            onClick={() => openForm()}
            type="button"
          >
            <Plus className="size-5" /> Ajouter un mapping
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
          <span className="text-caption text-on-surface-variant">Logiciel cible</span>
          <select
            className={inputClass}
            value={softwareFilter}
            onChange={(event) => setSoftwareFilter(event.target.value)}
          >
            <option value="">Tous</option>
            {TARGET_SOFTWARES.map((software) => (
              <option key={software} value={software}>
                {TARGET_SOFTWARE_LABELS[software] ?? software}
              </option>
            ))}
          </select>
        </label>
      </div>

      <div className="overflow-hidden rounded-xl bg-surface-container-lowest shadow-sm">
        {isLoading && mappings.length === 0 ? (
          <div className="p-xl text-center text-body-md text-on-surface-variant">
            Chargement des mappings…
          </div>
        ) : filtered.length === 0 ? (
          <div className="p-xl text-center text-body-md text-on-surface-variant">
            Aucun mapping pour ce logiciel.
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left">
              <thead className="bg-surface-container-low">
                <tr>
                  {["Rubrique", "Logiciel cible", "Code cible", ""].map((heading) => (
                    <th className="px-md py-sm font-label-md text-on-surface-variant" key={heading}>
                      {heading}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {filtered.map((mapping) => {
                  const item = items.byId.get(mapping.payroll_item_id);
                  return (
                    <tr className="border-t border-outline-variant/20" key={mapping.id}>
                      <td className="px-md py-md font-headline-md text-on-surface">
                        {item ? `${item.label} (${item.code})` : mapping.payroll_item_id}
                      </td>
                      <td className="px-md py-md text-on-surface-variant">
                        {TARGET_SOFTWARE_LABELS[mapping.target_software] ?? mapping.target_software}
                      </td>
                      <td className="px-md py-md">
                        <span className="rounded-full bg-primary-fixed px-sm py-xs text-caption text-on-primary-fixed">
                          {mapping.target_code}
                        </span>
                      </td>
                      <td className="whitespace-nowrap px-md py-md text-right">
                        <button
                          aria-label="Modifier le mapping"
                          className="rounded-full p-xs text-on-surface-variant hover:bg-surface-container-high hover:text-primary"
                          onClick={() => openForm(mapping)}
                          title="Modifier"
                          type="button"
                        >
                          <Pencil className="size-5" />
                        </button>
                        <button
                          aria-label="Supprimer le mapping"
                          className="rounded-full p-xs text-error hover:bg-error-container"
                          onClick={() => handleDelete(mapping)}
                          title="Supprimer"
                          type="button"
                        >
                          <Trash2 className="size-5" />
                        </button>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </div>

      {isOpen && (
        <FormModal
          title={editing ? "Modifier le mapping" : "Ajouter un mapping"}
          subtitle="Le code cible est celui attendu par le logiciel de paie lors de l'import."
          onClose={() => setIsOpen(false)}
        >
          <form className="grid gap-md md:grid-cols-2" onSubmit={submit}>
            <label className="flex flex-col gap-xs">
              <span>Rubrique</span>
              <select
                className={inputClass}
                required
                value={form.payrollItemId}
                onChange={(event) => setForm({ ...form, payrollItemId: event.target.value })}
              >
                <option value="">Sélectionner…</option>
                {items.options.map((item) => (
                  <option key={item.id} value={item.id}>
                    {item.label} ({item.code})
                  </option>
                ))}
              </select>
            </label>
            <label className="flex flex-col gap-xs">
              <span>Logiciel cible</span>
              <select
                className={inputClass}
                value={form.targetSoftware}
                onChange={(event) => setForm({ ...form, targetSoftware: event.target.value })}
              >
                {TARGET_SOFTWARES.map((software) => (
                  <option key={software} value={software}>
                    {TARGET_SOFTWARE_LABELS[software] ?? software}
                  </option>
                ))}
              </select>
            </label>
            <label className="flex flex-col gap-xs md:col-span-2">
              <span>Code cible</span>
              <input
                className={inputClass}
                maxLength={50}
                placeholder="ex. 1000 ou HSN"
                required
                value={form.targetCode}
                onChange={(event) => setForm({ ...form, targetCode: event.target.value })}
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

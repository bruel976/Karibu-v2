import { useEffect, useState, type FormEvent } from "react";
import { Pencil, Plus, Trash2 } from "lucide-react";
import { useSafePayrollItems } from "@/api/hooks/safe-hooks";
import {
  useCreatePayrollItem,
  useUpdatePayrollItem,
  useDeletePayrollItem,
} from "@/api/hooks/mutations";
import type { PayrollItem } from "@/api/types";
import { SectionHeader, FormModal, inputClass } from "./shared";

type ItemForm = {
  code: string;
  label: string;
  type: string;
  isActive: boolean;
};

const EMPTY_FORM: ItemForm = { code: "", label: "", type: "hourly", isActive: true };

/**
 * Rubriques de paie du tenant (les codes canoniques servent de vocabulaire
 * aux mappings vers les logiciels cibles).
 */
export function PayrollItemsSection() {
  const [isOpen, setIsOpen] = useState(false);
  const [editing, setEditing] = useState<PayrollItem | null>(null);
  const [form, setForm] = useState<ItemForm>(EMPTY_FORM);
  const [notice, setNotice] = useState("");

  const {
    data,
    status,
    isUsingFallback,
    execute: refetch,
  } = useSafePayrollItems({
    page: 1,
    per_page: 100,
  });
  const createMutation = useCreatePayrollItem();
  const updateMutation = useUpdatePayrollItem();
  const deleteMutation = useDeletePayrollItem();

  useEffect(() => {
    if (!notice) return;
    const timer = setTimeout(() => setNotice(""), 5000);
    return () => clearTimeout(timer);
  }, [notice]);

  const items = data?.data ?? [];

  const openForm = (item?: PayrollItem) => {
    setEditing(item ?? null);
    setForm(
      item
        ? {
            code: item.code,
            label: item.label,
            type: item.type,
            isActive: item.is_active !== false,
          }
        : EMPTY_FORM,
    );
    setIsOpen(true);
  };

  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    const payload = {
      code: form.code.trim().toUpperCase(),
      label: form.label.trim(),
      type: form.type.trim(),
      is_active: form.isActive,
    };
    try {
      if (editing) {
        await updateMutation.execute(editing.id, payload);
        setNotice("Rubrique modifiée.");
      } else {
        await createMutation.execute(payload);
        setNotice("Rubrique ajoutée.");
      }
      setIsOpen(false);
      void refetch();
    } catch (error) {
      setNotice(error instanceof Error ? error.message : "L'enregistrement a échoué.");
    }
  };

  const handleDelete = async (item: PayrollItem) => {
    if (!window.confirm(`Supprimer la rubrique ${item.code} ?`)) return;
    try {
      await deleteMutation.execute(item.id);
      setNotice("Rubrique supprimée.");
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
        title="Rubriques de paie"
        description="Codes et libellés du tenant, rattachés aux codes de votre logiciel via les mappings."
        action={
          <button
            className="flex items-center gap-xs rounded-full bg-primary px-lg py-sm text-on-primary"
            onClick={() => openForm()}
            type="button"
          >
            <Plus className="size-5" /> Ajouter une rubrique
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

      <div className="overflow-hidden rounded-xl bg-surface-container-lowest shadow-sm">
        {isLoading && items.length === 0 ? (
          <div className="p-xl text-center text-body-md text-on-surface-variant">
            Chargement des rubriques…
          </div>
        ) : items.length === 0 ? (
          <div className="p-xl text-center text-body-md text-on-surface-variant">
            Aucune rubrique configurée.
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left">
              <thead className="bg-surface-container-low">
                <tr>
                  {["Code", "Libellé", "Type", "Statut", ""].map((heading) => (
                    <th className="px-md py-sm font-label-md text-on-surface-variant" key={heading}>
                      {heading}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {items.map((item) => (
                  <tr className="border-t border-outline-variant/20" key={item.id}>
                    <td className="px-md py-md">
                      <span className="rounded-full bg-primary-fixed px-sm py-xs text-caption text-on-primary-fixed">
                        {item.code}
                      </span>
                    </td>
                    <td className="px-md py-md font-headline-md text-on-surface">{item.label}</td>
                    <td className="px-md py-md text-on-surface-variant">{item.type}</td>
                    <td className="px-md py-md">
                      <span
                        className={`rounded-full px-sm py-xs text-caption ${
                          item.is_active !== false
                            ? "bg-secondary-fixed/40 text-on-secondary-fixed"
                            : "bg-surface-container-high text-on-surface-variant"
                        }`}
                      >
                        {item.is_active !== false ? "Active" : "Inactive"}
                      </span>
                    </td>
                    <td className="whitespace-nowrap px-md py-md text-right">
                      <button
                        aria-label="Modifier la rubrique"
                        className="rounded-full p-xs text-on-surface-variant hover:bg-surface-container-high hover:text-primary"
                        onClick={() => openForm(item)}
                        title="Modifier"
                        type="button"
                      >
                        <Pencil className="size-5" />
                      </button>
                      <button
                        aria-label="Supprimer la rubrique"
                        className="rounded-full p-xs text-error hover:bg-error-container"
                        onClick={() => handleDelete(item)}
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
          title={editing ? "Modifier la rubrique" : "Ajouter une rubrique"}
          subtitle="Le code identifie la rubrique dans les lignes de paie et les exports."
          onClose={() => setIsOpen(false)}
        >
          <form className="grid gap-md md:grid-cols-2" onSubmit={submit}>
            <label className="flex flex-col gap-xs">
              <span>Code</span>
              <input
                className={inputClass}
                maxLength={50}
                placeholder="ex. H_NORM"
                required
                value={form.code}
                onChange={(event) => setForm({ ...form, code: event.target.value })}
              />
            </label>
            <label className="flex flex-col gap-xs">
              <span>Libellé</span>
              <input
                className={inputClass}
                maxLength={191}
                placeholder="ex. Heures normales"
                required
                value={form.label}
                onChange={(event) => setForm({ ...form, label: event.target.value })}
              />
            </label>
            <label className="flex flex-col gap-xs">
              <span>Type</span>
              <input
                className={inputClass}
                maxLength={50}
                placeholder="ex. hourly"
                required
                value={form.type}
                onChange={(event) => setForm({ ...form, type: event.target.value })}
              />
            </label>
            <label className="flex items-center gap-sm pt-lg">
              <input
                checked={form.isActive}
                type="checkbox"
                onChange={(event) => setForm({ ...form, isActive: event.target.checked })}
              />
              <span>Rubrique active</span>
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

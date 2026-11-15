import { useEffect, useRef, useState, type FormEvent } from "react";
import { Pencil, Plus, Trash2, Upload } from "lucide-react";
import { useSafePayrollFiles } from "@/api/hooks/safe-hooks";
import {
  useCreatePayrollFile,
  useUploadPayrollFile,
  useUpdatePayrollFile,
  useDeletePayrollFile,
} from "@/api/hooks/mutations";
import type { PayrollFile } from "@/api/types";
import { SectionHeader, FormModal, readStringArray, inputClass } from "./shared";

type FileForm = {
  number: string;
  establishments: string;
};

const EMPTY_FORM: FileForm = { number: "", establishments: "" };

/**
 * Dossiers de paie du tenant : rattachés aux employés pour l'export
 * (une ligne sans dossier déclenche un avertissement).
 */
export function PayrollFilesSection() {
  const [isOpen, setIsOpen] = useState(false);
  const [editing, setEditing] = useState<PayrollFile | null>(null);
  const [form, setForm] = useState<FileForm>(EMPTY_FORM);
  const [attachment, setAttachment] = useState<File | null>(null);
  const [notice, setNotice] = useState("");
  const fileInputRef = useRef<HTMLInputElement>(null);

  const {
    data,
    status,
    isUsingFallback,
    execute: refetch,
  } = useSafePayrollFiles({
    page: 1,
    per_page: 100,
  });
  const createMutation = useCreatePayrollFile();
  const uploadMutation = useUploadPayrollFile();
  const updateMutation = useUpdatePayrollFile();
  const deleteMutation = useDeletePayrollFile();

  useEffect(() => {
    if (!notice) return;
    const timer = setTimeout(() => setNotice(""), 5000);
    return () => clearTimeout(timer);
  }, [notice]);

  const files = data?.data ?? [];

  const openForm = (file?: PayrollFile) => {
    setEditing(file ?? null);
    setAttachment(null);
    setForm(
      file
        ? {
            number: file.number,
            establishments: readStringArray(file.establishments).join(", "),
          }
        : EMPTY_FORM,
    );
    setIsOpen(true);
  };

  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    const establishments = form.establishments
      .split(",")
      .map((item) => item.trim())
      .filter(Boolean);
    try {
      if (editing) {
        await updateMutation.execute(editing.id, {
          number: form.number.trim(),
          establishments,
        });
        setNotice("Dossier modifié.");
      } else if (attachment) {
        await uploadMutation.execute(attachment, {
          number: form.number.trim(),
          establishments,
        });
        setNotice("Dossier créé avec le fichier joint.");
      } else {
        await createMutation.execute({ number: form.number.trim(), establishments });
        setNotice("Dossier créé.");
      }
      setIsOpen(false);
      void refetch();
    } catch (error) {
      setNotice(error instanceof Error ? error.message : "L'enregistrement a échoué.");
    }
  };

  const handleDelete = async (file: PayrollFile) => {
    if (!window.confirm(`Supprimer le dossier ${file.number} ?`)) return;
    try {
      await deleteMutation.execute(file.id);
      setNotice("Dossier supprimé.");
      void refetch();
    } catch (error) {
      setNotice(error instanceof Error ? error.message : "La suppression a échoué.");
    }
  };

  const isLoading =
    status === "pending" ||
    createMutation.status === "pending" ||
    uploadMutation.status === "pending" ||
    updateMutation.status === "pending" ||
    deleteMutation.status === "pending";

  return (
    <section className="flex flex-col gap-lg">
      <SectionHeader
        title="Dossiers de paie"
        description="Entités juridiques rattachées aux employés pour l'export (ex. DOS-01)."
        action={
          <button
            className="flex items-center gap-xs rounded-full bg-primary px-lg py-sm text-on-primary"
            onClick={() => openForm()}
            type="button"
          >
            <Plus className="size-5" /> Ajouter un dossier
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
        {isLoading && files.length === 0 ? (
          <div className="p-xl text-center text-body-md text-on-surface-variant">
            Chargement des dossiers…
          </div>
        ) : files.length === 0 ? (
          <div className="p-xl text-center text-body-md text-on-surface-variant">
            Aucun dossier de paie configuré.
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left">
              <thead className="bg-surface-container-low">
                <tr>
                  {["Numéro", "Établissements", ""].map((heading) => (
                    <th className="px-md py-sm font-label-md text-on-surface-variant" key={heading}>
                      {heading}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {files.map((file) => (
                  <tr className="border-t border-outline-variant/20" key={file.id}>
                    <td className="px-md py-md font-headline-md text-on-surface">{file.number}</td>
                    <td className="px-md py-md text-on-surface-variant">
                      {readStringArray(file.establishments).length > 0
                        ? readStringArray(file.establishments).join(", ")
                        : "-"}
                    </td>
                    <td className="whitespace-nowrap px-md py-md text-right">
                      <button
                        aria-label="Modifier le dossier"
                        className="rounded-full p-xs text-on-surface-variant hover:bg-surface-container-high hover:text-primary"
                        onClick={() => openForm(file)}
                        title="Modifier"
                        type="button"
                      >
                        <Pencil className="size-5" />
                      </button>
                      <button
                        aria-label="Supprimer le dossier"
                        className="rounded-full p-xs text-error hover:bg-error-container"
                        onClick={() => handleDelete(file)}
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
          title={editing ? "Modifier le dossier" : "Ajouter un dossier"}
          subtitle="Un dossier sans établissement s'applique à tous les établissements du tenant."
          onClose={() => setIsOpen(false)}
        >
          <form className="grid gap-md" onSubmit={submit}>
            <label className="flex flex-col gap-xs">
              <span>Numéro de dossier</span>
              <input
                className={inputClass}
                maxLength={50}
                placeholder="ex. DOS-01"
                required
                value={form.number}
                onChange={(event) => setForm({ ...form, number: event.target.value })}
              />
            </label>
            <label className="flex flex-col gap-xs">
              <span>Établissements (séparés par des virgules)</span>
              <input
                className={inputClass}
                placeholder="ex. Site de Mamoudzou, Site de Dzoumogné"
                value={form.establishments}
                onChange={(event) => setForm({ ...form, establishments: event.target.value })}
              />
            </label>
            {!editing && (
              <div className="flex flex-col gap-xs">
                <span>Fichier joint (optionnel)</span>
                <input
                  accept=".pdf,.csv,.xlsx,.xls,.txt"
                  className="hidden"
                  ref={fileInputRef}
                  type="file"
                  onChange={(event) => setAttachment(event.target.files?.[0] ?? null)}
                />
                <button
                  className="flex items-center gap-xs rounded-lg bg-surface-container-low px-md py-sm text-label-md text-on-surface"
                  onClick={() => fileInputRef.current?.click()}
                  type="button"
                >
                  <Upload className="size-4" />
                  {attachment ? attachment.name : "Joindre un fichier…"}
                </button>
              </div>
            )}
            <div className="flex justify-end gap-sm">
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

import { useEffect, useState, type FormEvent } from "react";
import { Pencil, Plus, Trash2 } from "lucide-react";
import { useSafePayrollProfiles } from "@/api/hooks/safe-hooks";
import {
  useCreatePayrollProfile,
  useUpdatePayrollProfile,
  useDeletePayrollProfile,
} from "@/api/hooks/mutations";
import { useKaribuApi } from "@/api/react-provider";
import { EXPORT_PROFILE_FORMATS } from "@/api/types";
import type { ExportProfileFormat, PayrollProfile, PayrollProfileTemplate } from "@/api/types";
import { SectionHeader, FormModal, inputClass } from "./shared";

const FORMAT_LABELS: Record<ExportProfileFormat, string> = {
  csv: "CSV",
  fixed_width: "Largeur fixe",
  xlsx: "Excel (xlsx)",
};

type ProfileForm = {
  name: string;
  format: ExportProfileFormat;
  encoding: string;
  separator: string;
  decimalSeparator: string;
  decimalPlaces: string;
  includeHeader: boolean;
};

const EMPTY_FORM: ProfileForm = {
  name: "",
  format: "csv",
  encoding: "utf-8",
  separator: ";",
  decimalSeparator: ",",
  decimalPlaces: "2",
  includeHeader: true,
};

/**
 * Profils d'export : décrivent le fichier produit pour le logiciel de paie
 * (format, encodage, séparateurs, en-tête). Créables depuis les gabarits.
 */
export function ProfilesSection() {
  const [isOpen, setIsOpen] = useState(false);
  const [editing, setEditing] = useState<PayrollProfile | null>(null);
  const [form, setForm] = useState<ProfileForm>(EMPTY_FORM);
  const [templates, setTemplates] = useState<PayrollProfileTemplate[]>([]);
  const [templateId, setTemplateId] = useState("");
  const [notice, setNotice] = useState("");

  const karibuApi = useKaribuApi();
  const {
    data,
    status,
    isUsingFallback,
    execute: refetch,
  } = useSafePayrollProfiles({
    page: 1,
    per_page: 100,
  });
  const createMutation = useCreatePayrollProfile();
  const updateMutation = useUpdatePayrollProfile();
  const deleteMutation = useDeletePayrollProfile();

  useEffect(() => {
    let cancelled = false;
    karibuApi.payroll
      .getPayrollProfileTemplates()
      .then((result) => {
        if (!cancelled) setTemplates(result);
      })
      .catch(() => {
        // Les gabarits sont un confort : le formulaire manuel reste utilisable.
      });
    return () => {
      cancelled = true;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  useEffect(() => {
    if (!notice) return;
    const timer = setTimeout(() => setNotice(""), 5000);
    return () => clearTimeout(timer);
  }, [notice]);

  const profiles = data?.data ?? [];

  const applyTemplate = (id: string) => {
    setTemplateId(id);
    const template = templates.find((item) => item.id === id);
    if (!template) return;
    setForm((previous) => ({
      ...previous,
      name: previous.name || template.name,
      format: EXPORT_PROFILE_FORMATS.includes(template.format) ? template.format : previous.format,
    }));
  };

  const openForm = (profile?: PayrollProfile) => {
    setEditing(profile ?? null);
    setTemplateId("");
    setForm(
      profile
        ? {
            name: profile.name,
            format: profile.format,
            encoding: profile.encoding ?? "utf-8",
            separator: profile.separator ?? ";",
            decimalSeparator: profile.decimal_separator ?? ",",
            decimalPlaces: String(profile.decimal_places ?? 2),
            includeHeader: profile.include_header !== false,
          }
        : EMPTY_FORM,
    );
    setIsOpen(true);
  };

  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    const payload = {
      name: form.name.trim(),
      format: form.format,
      encoding: form.encoding.trim() || null,
      separator: form.separator || null,
      decimal_separator: form.decimalSeparator || null,
      decimal_places: Number(form.decimalPlaces) || 0,
      include_header: form.includeHeader,
    };
    try {
      if (editing) {
        await updateMutation.execute(editing.id, payload);
        setNotice("Profil modifié.");
      } else {
        await createMutation.execute(payload);
        setNotice("Profil créé. Pensez à l'activer comme profil par défaut côté tenant.");
      }
      setIsOpen(false);
      void refetch();
    } catch (error) {
      setNotice(error instanceof Error ? error.message : "L'enregistrement a échoué.");
    }
  };

  const handleDelete = async (profile: PayrollProfile) => {
    if (!window.confirm(`Supprimer le profil ${profile.name} ?`)) return;
    try {
      await deleteMutation.execute(profile.id);
      setNotice("Profil supprimé.");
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
        title="Profils d'export"
        description="Format de fichier appliqué lors de l'export : CSV, largeur fixe (Sage) ou Excel."
        action={
          <button
            className="flex items-center gap-xs rounded-full bg-primary px-lg py-sm text-on-primary"
            onClick={() => openForm()}
            type="button"
          >
            <Plus className="size-5" /> Ajouter un profil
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
        {isLoading && profiles.length === 0 ? (
          <div className="p-xl text-center text-body-md text-on-surface-variant">
            Chargement des profils…
          </div>
        ) : profiles.length === 0 ? (
          <div className="p-xl text-center text-body-md text-on-surface-variant">
            Aucun profil. Sans profil, l'export utilise le modèle CSV générique.
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left">
              <thead className="bg-surface-container-low">
                <tr>
                  {["Nom", "Format", "Encodage", "Séparateur", "En-tête", ""].map((heading) => (
                    <th className="px-md py-sm font-label-md text-on-surface-variant" key={heading}>
                      {heading}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {profiles.map((profile) => (
                  <tr className="border-t border-outline-variant/20" key={profile.id}>
                    <td className="px-md py-md font-headline-md text-on-surface">{profile.name}</td>
                    <td className="px-md py-md">
                      <span className="rounded-full bg-primary-fixed px-sm py-xs text-caption text-on-primary-fixed">
                        {FORMAT_LABELS[profile.format] ?? profile.format}
                      </span>
                    </td>
                    <td className="px-md py-md text-on-surface-variant">
                      {profile.encoding ?? "-"}
                    </td>
                    <td className="px-md py-md text-on-surface-variant">
                      {profile.separator ?? "-"}
                    </td>
                    <td className="px-md py-md text-on-surface-variant">
                      {profile.include_header !== false ? "Oui" : "Non"}
                    </td>
                    <td className="whitespace-nowrap px-md py-md text-right">
                      <button
                        aria-label="Modifier le profil"
                        className="rounded-full p-xs text-on-surface-variant hover:bg-surface-container-high hover:text-primary"
                        onClick={() => openForm(profile)}
                        title="Modifier"
                        type="button"
                      >
                        <Pencil className="size-5" />
                      </button>
                      <button
                        aria-label="Supprimer le profil"
                        className="rounded-full p-xs text-error hover:bg-error-container"
                        onClick={() => handleDelete(profile)}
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
          title={editing ? "Modifier le profil" : "Ajouter un profil"}
          subtitle="Les largeurs et codes exacts dépendent du paramétrage de votre dossier logiciel."
          onClose={() => setIsOpen(false)}
        >
          <form className="grid gap-md md:grid-cols-2" onSubmit={submit}>
            {!editing && templates.length > 0 && (
              <label className="flex flex-col gap-xs md:col-span-2">
                <span>Partir d'un gabarit (optionnel)</span>
                <select
                  className={inputClass}
                  value={templateId}
                  onChange={(event) => applyTemplate(event.target.value)}
                >
                  <option value="">Profil vierge</option>
                  {templates.map((template) => (
                    <option key={template.id} value={template.id}>
                      {template.name}
                    </option>
                  ))}
                </select>
              </label>
            )}
            <label className="flex flex-col gap-xs">
              <span>Nom</span>
              <input
                className={inputClass}
                maxLength={191}
                placeholder="ex. Export Sage 100"
                required
                value={form.name}
                onChange={(event) => setForm({ ...form, name: event.target.value })}
              />
            </label>
            <label className="flex flex-col gap-xs">
              <span>Format</span>
              <select
                className={inputClass}
                value={form.format}
                onChange={(event) =>
                  setForm({ ...form, format: event.target.value as ExportProfileFormat })
                }
              >
                {EXPORT_PROFILE_FORMATS.map((format) => (
                  <option key={format} value={format}>
                    {FORMAT_LABELS[format]}
                  </option>
                ))}
              </select>
            </label>
            <label className="flex flex-col gap-xs">
              <span>Encodage</span>
              <input
                className={inputClass}
                maxLength={30}
                placeholder="utf-8"
                value={form.encoding}
                onChange={(event) => setForm({ ...form, encoding: event.target.value })}
              />
            </label>
            <label className="flex flex-col gap-xs">
              <span>Séparateur</span>
              <input
                className={inputClass}
                maxLength={5}
                placeholder=";"
                value={form.separator}
                onChange={(event) => setForm({ ...form, separator: event.target.value })}
              />
            </label>
            <label className="flex flex-col gap-xs">
              <span>Séparateur décimal</span>
              <input
                className={inputClass}
                maxLength={5}
                placeholder=","
                value={form.decimalSeparator}
                onChange={(event) => setForm({ ...form, decimalSeparator: event.target.value })}
              />
            </label>
            <label className="flex flex-col gap-xs">
              <span>Décimales</span>
              <input
                className={inputClass}
                maxLength={1}
                min={0}
                type="number"
                value={form.decimalPlaces}
                onChange={(event) => setForm({ ...form, decimalPlaces: event.target.value })}
              />
            </label>
            <label className="flex items-center gap-sm pt-lg">
              <input
                checked={form.includeHeader}
                type="checkbox"
                onChange={(event) => setForm({ ...form, includeHeader: event.target.checked })}
              />
              <span>Inclure une ligne d'en-tête</span>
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

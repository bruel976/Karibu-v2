import { createFileRoute } from "@tanstack/react-router";
import { useEffect, useState, type FormEvent, type ChangeEvent } from "react";
import { X } from "lucide-react";
import { AdminLayout } from "@/components/AdminLayout";
import { useSafeTenantSettings } from "@/api/hooks/safe-hooks";
import { useUpdateTenantSettings } from "@/api/hooks/mutations";
import type { TenantSettings } from "@/api/types";

const SETTINGS_FIELDS: {
  key: keyof TenantForm;
  label: string;
  type: string;
  placeholder: string;
}[] = [
  {
    key: "company_name",
    label: "Nom de l'entreprise",
    type: "text",
    placeholder: "ex. Clinique Lagon Bleu",
  },
  {
    key: "company_email",
    label: "Email de contact",
    type: "email",
    placeholder: "contact@entreprise.fr",
  },
  { key: "phone", label: "Téléphone", type: "tel", placeholder: "+262 639 00 00 00" },
  {
    key: "address",
    label: "Adresse",
    type: "text",
    placeholder: "12 rue des Bougainvilliers, 97600 Mamoudzou",
  },
  {
    key: "timezone",
    label: "Fuseau horaire",
    type: "text",
    placeholder: "ex. UTC, Europe/Paris, Indian/Mayotte",
  },
];

type TenantForm = {
  company_name: string;
  company_email: string;
  phone: string;
  address: string;
  timezone: string;
  min_duration_minutes: string;
};

const EMPTY_FORM: TenantForm = {
  company_name: "",
  company_email: "",
  phone: "",
  address: "",
  timezone: "",
  min_duration_minutes: "",
};

function getStringValue(value: unknown): string {
  if (typeof value === "string") return value;
  if (value === null || value === undefined) return "";
  return String(value);
}

function settingsToForm(settings: TenantSettings | null): TenantForm {
  if (!settings) return EMPTY_FORM;
  return {
    company_name: getStringValue(settings["company_name"]) ?? "",
    company_email: getStringValue(settings["company_email"]) ?? "",
    phone: getStringValue(settings["phone"]) ?? "",
    address: getStringValue(settings["address"]) ?? "",
    timezone: getStringValue(settings["timezone"]) ?? "",
    min_duration_minutes: getStringValue(settings["min_duration_minutes"]) ?? "",
  };
}

function formToSettings(form: TenantForm): Record<string, string> {
  return {
    company_name: form.company_name,
    company_email: form.company_email,
    phone: form.phone,
    address: form.address,
    timezone: form.timezone,
    // Valeur réelle attendue par l'API : absente quand vide, pour ne pas
    // envoyer une chaîne à une règle de validation entière.
    ...(form.min_duration_minutes.trim()
      ? { min_duration_minutes: form.min_duration_minutes.trim() }
      : {}),
  };
}

export const Route = createFileRoute("/parametres")({
  component: Parametres,
  head: () => ({
    meta: [
      { title: "Paramètres — Karibu Dagoni" },
      {
        name: "description",
        content:
          "Configurez Karibu Dagoni : préférences de l'organisation, notifications et options de facturation selon votre rôle.",
      },
      { property: "og:title", content: "Paramètres — Karibu Dagoni" },
      {
        property: "og:description",
        content:
          "Préférences de l'organisation, notifications et options de facturation pour les administrateurs.",
      },
      { property: "og:url", content: "/parametres" },
      { property: "og:type", content: "website" },
    ],
    links: [{ rel: "canonical", href: "/parametres" }],
  }),
});

function Parametres() {
  const { data, status, error, isUsingFallback } = useSafeTenantSettings();
  const {
    execute: updateSettings,
    status: mutationStatus,
    error: mutationError,
  } = useUpdateTenantSettings();

  const [form, setForm] = useState<TenantForm>(EMPTY_FORM);
  const [notice, setNotice] = useState<{ type: "success" | "error"; message: string } | null>(null);

  useEffect(() => {
    setForm(settingsToForm(data));
  }, [data]);

  const handleChange = (event: ChangeEvent<HTMLInputElement>) => {
    const { name, value } = event.target;
    setForm((previous) => ({ ...previous, [name]: value }));
  };

  const handleSubmit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    setNotice(null);

    try {
      await updateSettings(formToSettings(form));
      setNotice({ type: "success", message: "Paramètres enregistrés avec succès." });
    } catch {
      setNotice({
        type: "error",
        message: mutationError?.message || "Une erreur est survenue lors de l'enregistrement.",
      });
    }
  };

  const isLoading = status === "pending";
  const isSaving = mutationStatus === "pending";

  return (
    <AdminLayout allowedRoles={["super_admin", "tenant_admin"]}>
      <div className="min-h-screen px-lg py-xl">
        <div className="mx-auto flex max-w-3xl flex-col gap-lg">
          <header>
            <h1 className="font-display-lg text-display-lg text-on-background">Paramètres</h1>
            <p className="mt-xs font-body-lg text-body-lg text-on-surface-variant">
              Configurez les informations de votre espace et de votre organisation.
            </p>
          </header>

          {isUsingFallback && (
            <div className="rounded-lg bg-tertiary-fixed/30 px-md py-sm text-body-md text-on-surface">
              Mode démonstration actif : les données affichées sont simulées.
            </div>
          )}

          {notice && (
            <div
              className={`flex items-center justify-between rounded-lg px-md py-sm text-body-md ${
                notice.type === "success"
                  ? "bg-secondary-fixed/30 text-on-surface"
                  : "bg-error-container/30 text-on-error-container"
              }`}
            >
              <span>{notice.message}</span>
              <button
                aria-label="Fermer la notification"
                className="text-on-surface-variant"
                onClick={() => setNotice(null)}
                type="button"
              >
                <X className="size-5" />
              </button>
            </div>
          )}

          {status === "error" && error && (
            <div className="rounded-lg bg-error-container/30 px-md py-sm text-body-md text-on-error-container">
              Impossible de charger les paramètres : {error.message}
            </div>
          )}

          <section className="rounded-2xl bg-surface-container-lowest p-lg shadow-[0_4px_20px_rgba(0,0,0,0.02)]">
            {isLoading ? (
              <div className="flex min-h-[12rem] items-center justify-center text-on-surface-variant">
                Chargement des paramètres...
              </div>
            ) : (
              <form className="flex flex-col gap-lg" onSubmit={handleSubmit}>
                <div className="grid grid-cols-1 gap-md md:grid-cols-2">
                  {SETTINGS_FIELDS.map(({ key, label, type, placeholder }) => (
                    <label
                      className={`flex flex-col gap-xs ${key === "address" ? "md:col-span-2" : ""}`}
                      key={key}
                    >
                      <span className="font-label-md text-label-md text-on-surface">{label}</span>
                      <input
                        className="rounded-lg border border-outline-variant bg-surface-container-low px-sm py-sm text-body-md text-on-surface outline-none focus:border-primary focus:ring-2 focus:ring-primary/20"
                        name={key}
                        placeholder={placeholder}
                        required
                        type={type}
                        value={form[key]}
                        onChange={handleChange}
                      />
                    </label>
                  ))}
                </div>

                <div className="rounded-xl bg-surface-container-low p-md">
                  <h3 className="font-headline-md text-headline-md text-on-surface">
                    Détection d'anomalies
                  </h3>
                  <p className="mt-xs text-body-md text-on-surface-variant">
                    Une mission plus courte que ce seuil (en minutes) est signalée comme de durée
                    anormale. 60 minutes par défaut ; abaissez-le si vos visites courtes
                    (médication, surveillance) sont la norme.
                  </p>
                  <label className="mt-md flex max-w-xs flex-col gap-xs">
                    <span className="font-label-md text-label-md text-on-surface">
                      Durée minimale d'une mission (minutes)
                    </span>
                    <input
                      className="rounded-lg border border-outline-variant bg-surface px-sm py-sm text-body-md text-on-surface outline-none focus:border-primary focus:ring-2 focus:ring-primary/20"
                      max="720"
                      min="0"
                      name="min_duration_minutes"
                      type="number"
                      value={form.min_duration_minutes}
                      onChange={handleChange}
                    />
                  </label>
                </div>

                <div className="flex justify-end gap-sm border-t border-outline-variant/20 pt-lg">
                  <button
                    className="rounded-full px-md py-sm font-label-md text-label-md text-on-surface hover:bg-surface-container-high"
                    disabled={isSaving}
                    onClick={() => setForm(settingsToForm(data))}
                    type="button"
                  >
                    Réinitialiser
                  </button>
                  <button
                    className="rounded-full bg-primary px-lg py-sm font-label-md text-label-md text-on-primary hover:bg-primary-container disabled:opacity-50"
                    disabled={isSaving}
                    type="submit"
                  >
                    {isSaving ? "Enregistrement..." : "Enregistrer les modifications"}
                  </button>
                </div>
              </form>
            )}
          </section>
        </div>
      </div>
    </AdminLayout>
  );
}

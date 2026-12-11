import { createFileRoute } from "@tanstack/react-router";
import { useEffect, useState, type FormEvent, type ChangeEvent } from "react";
import { X } from "lucide-react";
import { AdminLayout } from "@/components/AdminLayout";
import { useSafeTenantSettings } from "@/api/hooks/safe-hooks";
import { useUpdateTenantSettings } from "@/api/hooks/mutations";
import { userMessageForError } from "@/api/utils/errors";
import type { TenantSettings } from "@/api/types";

const SETTINGS_FIELDS: {
  key: "name" | "siret" | "address";
  label: string;
  type: string;
  placeholder: string;
}[] = [
  {
    key: "name",
    label: "Nom de l'entreprise",
    type: "text",
    placeholder: "ex. Clinique de Mamoudzou",
  },
  {
    key: "siret",
    label: "SIRET",
    type: "text",
    placeholder: "14 chiffres",
  },
  {
    key: "address",
    label: "Adresse",
    type: "text",
    placeholder: "12 rue des Bougainvilliers, 97600 Mamoudzou",
  },
];

type TenantForm = {
  name: string;
  siret: string;
  address: string;
  signature_required: boolean;
  geolocation_required: boolean;
  sms_notifications: boolean;
  standard_start_time: string;
  late_threshold_minutes: string;
  min_duration_minutes: string;
  payroll_target_software: string;
  payroll_management_mode: string;
  payroll_night_start: string;
  payroll_night_end: string;
};

const EMPTY_FORM: TenantForm = {
  name: "",
  siret: "",
  address: "",
  signature_required: false,
  geolocation_required: false,
  sms_notifications: false,
  standard_start_time: "",
  late_threshold_minutes: "",
  min_duration_minutes: "",
  payroll_target_software: "",
  payroll_management_mode: "",
  payroll_night_start: "",
  payroll_night_end: "",
};

function getStringValue(value: unknown): string {
  if (typeof value === "string") return value;
  if (value === null || value === undefined) return "";
  return String(value);
}

function getBoolValue(value: unknown): boolean {
  return value === true || value === 1 || value === "1";
}

/** L'API rend les heures en « HH:MM:SS » ; les champs time attendent « HH:MM ». */
function getTimeValue(value: unknown): string {
  return getStringValue(value).slice(0, 5);
}

function settingsToForm(settings: TenantSettings | null): TenantForm {
  if (!settings) return EMPTY_FORM;
  return {
    name: getStringValue(settings["name"]),
    siret: getStringValue(settings["siret"]),
    address: getStringValue(settings["address"]),
    signature_required: getBoolValue(settings["signature_required"]),
    geolocation_required: getBoolValue(settings["geolocation_required"]),
    sms_notifications: getBoolValue(settings["sms_notifications"]),
    standard_start_time: getTimeValue(settings["standard_start_time"]),
    late_threshold_minutes: getStringValue(settings["late_threshold_minutes"]),
    min_duration_minutes: getStringValue(settings["min_duration_minutes"]),
    payroll_target_software: getStringValue(settings["payroll_target_software"]),
    payroll_management_mode: getStringValue(settings["payroll_management_mode"]),
    payroll_night_start: getTimeValue(settings["payroll_night_start"]),
    payroll_night_end: getTimeValue(settings["payroll_night_end"]),
  };
}

/**
 * Options du forfait courant, telles que `GET /tenant/settings` les joint au
 * plan. `null` quand l'API ne les expose pas (ancien format, mode démo) :
 * dans ce cas on ne grise rien plutôt que de bloquer à tort.
 */
function planOptions(settings: TenantSettings | null): string[] | null {
  const plan = settings?.["plan"];
  if (typeof plan !== "object" || plan === null) return null;
  const options = (plan as Record<string, unknown>)["options"];
  if (!Array.isArray(options)) return null;
  return options.filter((option): option is string => typeof option === "string");
}

// Clés du contrat PATCH /tenant/settings — le tenant ne porte ni e-mail ni
// téléphone (ce sont ceux du référent) et son fuseau est fixé à Mayotte côté
// serveur ; on n'envoie donc que ce que l'API sait traiter. Les champs liés à
// une option absente du forfait sont omis : les griser ne doit pas valoir
// « éteindre » à l'enregistrement.
function formToSettings(form: TenantForm, options: string[] | null): Record<string, unknown> {
  const hasOption = (slug: string) => options === null || options.includes(slug);
  const asNumber = (value: string) => (value.trim() ? Number(value) : undefined);

  return {
    name: form.name,
    siret: form.siret,
    address: form.address,
    signature_required: form.signature_required,
    ...(hasOption("geolocation") ? { geolocation_required: form.geolocation_required } : {}),
    ...(hasOption("sms") ? { sms_notifications: form.sms_notifications } : {}),
    ...(form.standard_start_time ? { standard_start_time: form.standard_start_time } : {}),
    ...(asNumber(form.late_threshold_minutes) !== undefined
      ? { late_threshold_minutes: asNumber(form.late_threshold_minutes) }
      : {}),
    ...(asNumber(form.min_duration_minutes) !== undefined
      ? { min_duration_minutes: asNumber(form.min_duration_minutes) }
      : {}),
    ...(form.payroll_target_software.trim()
      ? { payroll_target_software: form.payroll_target_software.trim() }
      : {}),
    payroll_management_mode: form.payroll_management_mode.trim() || null,
    ...(form.payroll_night_start ? { payroll_night_start: form.payroll_night_start } : {}),
    ...(form.payroll_night_end ? { payroll_night_end: form.payroll_night_end } : {}),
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

const inputClassName =
  "rounded-lg border border-outline-variant bg-surface-container-low px-sm py-sm text-body-md text-on-surface outline-none focus:border-primary focus:ring-2 focus:ring-primary/20 disabled:opacity-50";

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

  const options = planOptions(data);
  const hasOption = (slug: string) => options === null || options.includes(slug);

  const handleChange = (event: ChangeEvent<HTMLInputElement>) => {
    const { name, value, type, checked } = event.target;
    setForm((previous) => ({
      ...previous,
      [name]: type === "checkbox" ? checked : value,
    }));
  };

  const handleSubmit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    setNotice(null);

    try {
      await updateSettings(formToSettings(form, options));
      setNotice({ type: "success", message: "Paramètres enregistrés avec succès." });
    } catch {
      setNotice({
        type: "error",
        // userMessageForError recompose les erreurs de validation champ par
        // champ depuis `details` — le message générique de l'enveloppe ne dirait pas quoi corriger.
        message: mutationError
          ? userMessageForError(mutationError)
          : "Une erreur est survenue lors de l'enregistrement.",
      });
    }
  };

  const isLoading = status === "pending";
  const isSaving = mutationStatus === "pending";

  const requirement = (
    key: "signature_required" | "geolocation_required" | "sms_notifications",
    label: string,
    hint: string,
    optionSlug?: string,
  ) => {
    const included = optionSlug === undefined || hasOption(optionSlug);
    return (
      <div key={key}>
        <label className="flex items-center gap-sm">
          <input
            checked={form[key]}
            disabled={!included}
            name={key}
            onChange={handleChange}
            type="checkbox"
          />
          <span className="font-label-md text-label-md text-on-surface">{label}</span>
        </label>
        <p className="mt-xs text-body-sm text-on-surface-variant">
          {included
            ? hint
            : "Option absente de votre forfait : ce réglage est inactif. Contactez la plateforme pour l'activer."}
        </p>
      </div>
    );
  };

  const numberField = (
    key: "late_threshold_minutes" | "min_duration_minutes",
    label: string,
    hint: string,
    max: number,
  ) => (
    <label className="flex flex-col gap-xs">
      <span className="font-label-md text-label-md text-on-surface">{label}</span>
      <input
        className={inputClassName}
        max={max}
        min="0"
        name={key}
        onChange={handleChange}
        type="number"
        value={form[key]}
      />
      <span className="text-body-sm text-on-surface-variant">{hint}</span>
    </label>
  );

  const timeField = (
    key: "standard_start_time" | "payroll_night_start" | "payroll_night_end",
    label: string,
  ) => (
    <label className="flex flex-col gap-xs">
      <span className="font-label-md text-label-md text-on-surface">{label}</span>
      <input
        className={inputClassName}
        name={key}
        onChange={handleChange}
        type="time"
        value={form[key]}
      />
    </label>
  );

  return (
    <AdminLayout allowedRoles={["tenant_admin"]}>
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
                        className={inputClassName}
                        name={key}
                        placeholder={placeholder}
                        required={key !== "siret"}
                        type={type}
                        value={form[key]}
                        onChange={handleChange}
                      />
                    </label>
                  ))}
                </div>

                <div className="rounded-xl bg-surface-container-low p-md">
                  <h3 className="font-headline-md text-headline-md text-on-surface">
                    Exigences de pointage
                  </h3>
                  <p className="mt-xs text-body-md text-on-surface-variant">
                    Ce qui est demandé à l'employé à l'arrivée comme au départ, et ce qui déclenche
                    une anomalie.
                  </p>
                  <div className="mt-md flex flex-col gap-md">
                    {requirement(
                      "signature_required",
                      "Signature exigée",
                      "Employé et bénéficiaire signent sur l'écran de pointage.",
                    )}
                    {requirement(
                      "geolocation_required",
                      "Géolocalisation exigée",
                      "La position est relevée à chaque pointage ; son absence ou une précision médiocre est signalée.",
                      "geolocation",
                    )}
                    {requirement(
                      "sms_notifications",
                      "Notifications SMS",
                      "Rappels et alertes envoyés par SMS aux employés concernés.",
                      "sms",
                    )}
                  </div>
                </div>

                <div className="rounded-xl bg-surface-container-low p-md">
                  <h3 className="font-headline-md text-headline-md text-on-surface">
                    Horaires et retards
                  </h3>
                  <p className="mt-xs text-body-md text-on-surface-variant">
                    L'heure de début standard sert de référence au compteur de retards des rapports
                    mensuels.
                  </p>
                  <div className="mt-md grid grid-cols-1 gap-md md:grid-cols-2">
                    {timeField("standard_start_time", "Heure de début standard")}
                    {numberField(
                      "late_threshold_minutes",
                      "Tolérance de retard (minutes)",
                      "Au-delà, l'arrivée est signalée comme tardive.",
                      1440,
                    )}
                    {numberField(
                      "min_duration_minutes",
                      "Durée minimale d'une mission (minutes)",
                      "60 minutes par défaut ; plus courte = anomalie de durée.",
                      720,
                    )}
                  </div>
                </div>

                <div className="rounded-xl bg-surface-container-low p-md">
                  <h3 className="font-headline-md text-headline-md text-on-surface">
                    Paie par défaut
                  </h3>
                  <p className="mt-xs text-body-md text-on-surface-variant">
                    Valeurs proposées par défaut aux exports et à la ventilation de la paie.
                  </p>
                  <div className="mt-md grid grid-cols-1 gap-md md:grid-cols-2">
                    <label className="flex flex-col gap-xs">
                      <span className="font-label-md text-label-md text-on-surface">
                        Logiciel de paie cible
                      </span>
                      <input
                        className={inputClassName}
                        name="payroll_target_software"
                        onChange={handleChange}
                        placeholder="ex. generic"
                        type="text"
                        value={form.payroll_target_software}
                      />
                    </label>
                    <label className="flex flex-col gap-xs">
                      <span className="font-label-md text-label-md text-on-surface">
                        Mode de gestion
                      </span>
                      <input
                        className={inputClassName}
                        name="payroll_management_mode"
                        onChange={handleChange}
                        placeholder="Optionnel"
                        type="text"
                        value={form.payroll_management_mode}
                      />
                    </label>
                    {timeField("payroll_night_start", "Plage de nuit — début")}
                    {timeField("payroll_night_end", "Plage de nuit — fin")}
                  </div>
                  <p className="mt-xs text-body-sm text-on-surface-variant">
                    Les heures de nuit majorées sont calculées entre le début et la fin ci-dessus
                    (21 h – 6 h par défaut).
                  </p>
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

import { createFileRoute } from "@tanstack/react-router";
import { useEffect, useState, type FormEvent, type ChangeEvent } from "react";
import { AlertTriangle, X } from "lucide-react";
import { AdminLayout } from "@/components/AdminLayout";
import { useKaribuApi } from "@/api/react-provider";
import { userMessageForError } from "@/api/utils/errors";
import type { OtpMode, PlatformSettings } from "@/api/types";

export const Route = createFileRoute("/plateforme")({
  component: Plateforme,
  head: () => ({
    meta: [
      { title: "Serveur email — Karibu Dagoni" },
      {
        name: "description",
        content:
          "Configurez le compte d'envoi SMTP de la plateforme Karibu Dagoni et testez la délivrance des emails.",
      },
      { property: "og:title", content: "Serveur email — Karibu Dagoni" },
      { property: "og:url", content: "/plateforme" },
      { property: "og:type", content: "website" },
    ],
    links: [{ rel: "canonical", href: "/plateforme" }],
  }),
});

type SmtpForm = {
  host: string;
  port: string;
  secure: boolean;
  user: string;
  password: string;
  from: string;
};

const EMPTY_FORM: SmtpForm = {
  host: "",
  port: "587",
  secure: false,
  user: "",
  password: "",
  from: "",
};

const OTP_MODE_OPTIONS: { value: OtpMode; label: string; hint: string }[] = [
  {
    value: "email",
    label: "Email",
    hint: "Le code de connexion est envoyé à l'adresse de l'utilisateur (SMS en repli si aucune adresse).",
  },
  {
    value: "twilio",
    label: "SMS (Twilio)",
    hint: "Le code est envoyé par SMS via Twilio — nécessite un compte Twilio configuré.",
  },
  {
    value: "stub",
    label: "Stub (développement)",
    hint: "Aucun envoi réel : réservé aux environnements de test.",
  },
];

function Plateforme() {
  const karibuApi = useKaribuApi();

  const [settings, setSettings] = useState<PlatformSettings | null>(null);
  const [loadError, setLoadError] = useState<string | null>(null);
  const [isLoading, setIsLoading] = useState(true);

  const [form, setForm] = useState<SmtpForm>(EMPTY_FORM);
  const [otpMode, setOtpMode] = useState<OtpMode>("email");
  const [notice, setNotice] = useState<{ type: "success" | "error"; message: string } | null>(null);
  const [isSaving, setIsSaving] = useState(false);

  const [testRecipient, setTestRecipient] = useState("");
  const [testResult, setTestResult] = useState<{
    type: "success" | "error";
    message: string;
  } | null>(null);
  const [isTesting, setIsTesting] = useState(false);

  useEffect(() => {
    let cancelled = false;
    (async () => {
      try {
        const data = await karibuApi.admin.getPlatformSettings();
        if (cancelled) return;
        setSettings(data);
        setOtpMode(data.otp_mode);
        setForm({
          host: data.smtp.host,
          port: String(data.smtp.port),
          secure: data.smtp.secure,
          user: data.smtp.user,
          // Le serveur ne rend que le masque : le champ reste vide et n'est
          // envoyé que si l'utilisateur saisit une nouvelle valeur.
          password: "",
          from: data.smtp.from,
        });
      } catch (error) {
        if (!cancelled) setLoadError(userMessageForError(error));
      } finally {
        if (!cancelled) setIsLoading(false);
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [karibuApi]);

  const handleChange = (event: ChangeEvent<HTMLInputElement>) => {
    const { name, value, type, checked } = event.target;
    setForm((previous) => ({ ...previous, [name]: type === "checkbox" ? checked : value }));
  };

  const handleSubmit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    setNotice(null);
    setIsSaving(true);

    try {
      const updated = await karibuApi.admin.updatePlatformSettings({
        otp_mode: otpMode,
        smtp: {
          host: form.host,
          ...(form.port.trim() ? { port: Number(form.port) } : {}),
          secure: form.secure,
          user: form.user,
          from: form.from,
          ...(form.password !== "" ? { password: form.password } : {}),
        },
      });
      setSettings(updated);
      setForm((previous) => ({ ...previous, password: "" }));
      setNotice({ type: "success", message: "Configuration enregistrée." });
    } catch (error) {
      setNotice({ type: "error", message: userMessageForError(error) });
    } finally {
      setIsSaving(false);
    }
  };

  const handleTestEmail = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    setTestResult(null);
    setIsTesting(true);

    try {
      const result = await karibuApi.admin.testEmailSettings(testRecipient.trim());
      setTestResult({
        type: "success",
        message: `Email de test envoyé à ${result.to} via « ${result.transport} ».`,
      });
    } catch (error) {
      setTestResult({ type: "error", message: userMessageForError(error) });
    } finally {
      setIsTesting(false);
    }
  };

  const hasStoredPassword = settings?.smtp.password !== "" && settings !== null;

  return (
    <AdminLayout allowedRoles={["super_admin"]}>
      <div className="min-h-screen px-lg py-xl">
        <div className="mx-auto flex max-w-3xl flex-col gap-lg">
          <header>
            <h1 className="font-display-lg text-display-lg text-on-background">Serveur email</h1>
            <p className="mt-xs font-body-lg text-body-lg text-on-surface-variant">
              Compte d'envoi utilisé pour les codes de connexion et les emails de la plateforme.
            </p>
          </header>

          {settings !== null && !settings.smtp.configured && (
            <div
              className="flex items-start gap-sm rounded-lg bg-error-container/40 px-md py-md text-body-md text-on-error-container"
              role="alert"
            >
              <AlertTriangle className="mt-0.5 size-5 shrink-0" />
              <span>
                <strong className="block">Aucun envoi e-mail réel n'est configuré.</strong>
                Sans hôte SMTP ci-dessous (ni transport SMTP côté serveur), les codes de connexion
                par e-mail n'atteignent personne — ils sont seulement écrits dans les journaux du
                serveur. Renseignez le compte SMTP, enregistrez, puis lancez le test d'envoi.
              </span>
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

          {loadError && (
            <div className="rounded-lg bg-error-container/30 px-md py-sm text-body-md text-on-error-container">
              Impossible de charger la configuration : {loadError}
            </div>
          )}

          <section className="rounded-2xl bg-surface-container-lowest p-lg shadow-[0_4px_20px_rgba(0,0,0,0.02)]">
            {isLoading ? (
              <div className="flex min-h-[12rem] items-center justify-center text-on-surface-variant">
                Chargement de la configuration...
              </div>
            ) : (
              <form className="flex flex-col gap-lg" onSubmit={handleSubmit}>
                <div className="flex items-center justify-between">
                  <h2 className="font-headline-md text-headline-md text-on-surface">
                    Envoi des codes de connexion
                  </h2>
                </div>
                <div className="flex flex-col gap-sm">
                  {OTP_MODE_OPTIONS.map((option) => (
                    <label
                      className="flex cursor-pointer items-start gap-sm rounded-xl bg-surface-container-low p-md"
                      key={option.value}
                    >
                      <input
                        checked={otpMode === option.value}
                        className="mt-1"
                        name="otp_mode"
                        onChange={() => setOtpMode(option.value)}
                        type="radio"
                      />
                      <span>
                        <span className="block font-label-md text-label-md text-on-surface">
                          {option.label}
                        </span>
                        <span className="block text-body-sm text-on-surface-variant">
                          {option.hint}
                        </span>
                      </span>
                    </label>
                  ))}
                </div>

                <div className="flex items-center justify-between border-t border-outline-variant/20 pt-lg">
                  <h2 className="font-headline-md text-headline-md text-on-surface">Compte SMTP</h2>
                  <span
                    className={`rounded-full px-sm py-xs font-label-md text-label-md ${
                      settings?.smtp.configured
                        ? "bg-secondary-fixed/30 text-on-surface"
                        : "bg-error-container/30 text-on-error-container"
                    }`}
                  >
                    {settings?.smtp.configured ? "Configuré" : "Non configuré"}
                  </span>
                </div>
                <p className="text-body-md text-on-surface-variant">
                  Sans hôte SMTP renseigné, les emails partent dans les journaux du serveur au lieu
                  d'atteindre leurs destinataires.
                </p>

                <div className="grid grid-cols-1 gap-md md:grid-cols-2">
                  <label className="flex flex-col gap-xs md:col-span-2">
                    <span className="font-label-md text-label-md text-on-surface">Hôte SMTP</span>
                    <input
                      className="rounded-lg border border-outline-variant bg-surface-container-low px-sm py-sm text-body-md text-on-surface outline-none focus:border-primary focus:ring-2 focus:ring-primary/20"
                      name="host"
                      onChange={handleChange}
                      placeholder="ex. smtp.ionos.fr"
                      type="text"
                      value={form.host}
                    />
                  </label>
                  <label className="flex flex-col gap-xs">
                    <span className="font-label-md text-label-md text-on-surface">Port</span>
                    <input
                      className="rounded-lg border border-outline-variant bg-surface-container-low px-sm py-sm text-body-md text-on-surface outline-none focus:border-primary focus:ring-2 focus:ring-primary/20"
                      max="65535"
                      min="1"
                      name="port"
                      onChange={handleChange}
                      type="number"
                      value={form.port}
                    />
                  </label>
                  <label className="flex items-center gap-sm self-end pb-sm">
                    <input
                      checked={form.secure}
                      name="secure"
                      onChange={handleChange}
                      type="checkbox"
                    />
                    <span className="font-label-md text-label-md text-on-surface">
                      Connexion chiffrée (TLS/SMTPS)
                    </span>
                  </label>
                  <label className="flex flex-col gap-xs">
                    <span className="font-label-md text-label-md text-on-surface">Utilisateur</span>
                    <input
                      autoComplete="off"
                      className="rounded-lg border border-outline-variant bg-surface-container-low px-sm py-sm text-body-md text-on-surface outline-none focus:border-primary focus:ring-2 focus:ring-primary/20"
                      name="user"
                      onChange={handleChange}
                      placeholder="ex. noreply@karibu-mayotte.fr"
                      type="text"
                      value={form.user}
                    />
                  </label>
                  <label className="flex flex-col gap-xs">
                    <span className="font-label-md text-label-md text-on-surface">
                      Mot de passe
                    </span>
                    <input
                      autoComplete="new-password"
                      className="rounded-lg border border-outline-variant bg-surface-container-low px-sm py-sm text-body-md text-on-surface outline-none focus:border-primary focus:ring-2 focus:ring-primary/20"
                      name="password"
                      onChange={handleChange}
                      placeholder={hasStoredPassword ? "Inchangé si vide" : "Mot de passe SMTP"}
                      type="password"
                      value={form.password}
                    />
                    {hasStoredPassword && (
                      <span className="text-body-sm text-on-surface-variant">
                        Un mot de passe est enregistré ; il n'est remplacé que si vous en saisissez
                        un nouveau.
                      </span>
                    )}
                  </label>
                  <label className="flex flex-col gap-xs md:col-span-2">
                    <span className="font-label-md text-label-md text-on-surface">Expéditeur</span>
                    <input
                      className="rounded-lg border border-outline-variant bg-surface-container-low px-sm py-sm text-body-md text-on-surface outline-none focus:border-primary focus:ring-2 focus:ring-primary/20"
                      name="from"
                      onChange={handleChange}
                      placeholder="Karibu Dagoni <noreply@karibu-mayotte.fr>"
                      type="text"
                      value={form.from}
                    />
                  </label>
                </div>

                <div className="flex justify-end gap-sm border-t border-outline-variant/20 pt-lg">
                  <button
                    className="rounded-full bg-primary px-lg py-sm font-label-md text-label-md text-on-primary hover:bg-primary-container disabled:opacity-50"
                    disabled={isSaving}
                    type="submit"
                  >
                    {isSaving ? "Enregistrement..." : "Enregistrer la configuration"}
                  </button>
                </div>
              </form>
            )}
          </section>

          <section className="rounded-2xl bg-surface-container-lowest p-lg shadow-[0_4px_20px_rgba(0,0,0,0.02)]">
            <h2 className="font-headline-md text-headline-md text-on-surface">
              Envoyer un email de test
            </h2>
            <p className="mt-xs text-body-md text-on-surface-variant">
              Vérifie que le compte configuré (ou, à défaut, celui de l'environnement) atteint
              réellement une boîte de réception.
            </p>
            {testResult && (
              <div
                className={`mt-md rounded-lg px-md py-sm text-body-md ${
                  testResult.type === "success"
                    ? "bg-secondary-fixed/30 text-on-surface"
                    : "bg-error-container/30 text-on-error-container"
                }`}
              >
                {testResult.message}
              </div>
            )}
            <form className="mt-md flex flex-wrap items-end gap-sm" onSubmit={handleTestEmail}>
              <label className="flex min-w-60 flex-1 flex-col gap-xs">
                <span className="font-label-md text-label-md text-on-surface">Destinataire</span>
                <input
                  className="rounded-lg border border-outline-variant bg-surface-container-low px-sm py-sm text-body-md text-on-surface outline-none focus:border-primary focus:ring-2 focus:ring-primary/20"
                  onChange={(event) => setTestRecipient(event.target.value)}
                  placeholder="vous@exemple.fr"
                  required
                  type="email"
                  value={testRecipient}
                />
              </label>
              <button
                className="rounded-full border border-outline px-lg py-sm font-label-md text-label-md text-on-surface hover:bg-surface-container-high disabled:opacity-50"
                disabled={isTesting || isLoading}
                type="submit"
              >
                {isTesting ? "Envoi..." : "Envoyer le test"}
              </button>
            </form>
          </section>
        </div>
      </div>
    </AdminLayout>
  );
}

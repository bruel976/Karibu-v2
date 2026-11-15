import { createFileRoute } from "@tanstack/react-router";
import { useEffect, useMemo, useState, type FormEvent } from "react";
import { AdminLayout } from "@/components/AdminLayout";
import { useSafeWebhookDeliveries, useSafeWebhooks } from "@/api/hooks/safe-hooks";
import {
  useCreateWebhook,
  useUpdateWebhook,
  useDeleteWebhook,
  useRegenerateWebhookSecret,
} from "@/api/hooks/mutations";
import type { WebhookSubscription } from "@/api/types";
import { Pencil, Plus, RefreshCw, Trash2, X } from "lucide-react";

/// Événements émis par la plateforme (contrat serveur, WebhookContract::EVENTS).
const AVAILABLE_EVENTS: { value: string; label: string }[] = [
  { value: "pointage.arrival", label: "Arrivée d'un pointage" },
  { value: "pointage.departure", label: "Départ d'un pointage" },
  { value: "invoice.paid", label: "Facture payée" },
  { value: "invoice.overdue", label: "Facture impayée" },
  { value: "employee.invited", label: "Employé invité" },
  { value: "employee.deactivated", label: "Employé désactivé" },
  { value: "tenant.created", label: "Tenant créé" },
  { value: "tenant.updated", label: "Tenant mis à jour" },
  { value: "tenant.cancelled", label: "Tenant résilié" },
  { value: "period.closed", label: "Période de paie clôturée" },
  { value: "export.ready", label: "Export prêt" },
];

const EVENT_LABELS = new Map(AVAILABLE_EVENTS.map((event) => [event.value, event.label]));

const DELIVERY_STATUS_LABELS: Record<string, string> = {
  pending: "En attente",
  success: "Livrée",
  failed: "Échec",
};

const DELIVERY_STATUS_CLASSES: Record<string, string> = {
  pending: "bg-tertiary-fixed/40 text-on-surface",
  success: "bg-secondary-fixed/40 text-on-secondary-fixed",
  failed: "bg-error-container text-on-error-container",
};

function eventLabel(event: string): string {
  return EVENT_LABELS.get(event) ?? event;
}

function formatDateTime(isoDate: string | undefined): string {
  if (!isoDate) return "—";
  const date = new Date(isoDate);
  if (Number.isNaN(date.getTime())) return "—";
  const pad = (value: number) => String(value).padStart(2, "0");
  return `${pad(date.getDate())}/${pad(date.getMonth() + 1)}/${date.getFullYear()} ${pad(date.getHours())}:${pad(date.getMinutes())}`;
}

function maskSecret(secret: string): string {
  return secret.length <= 8 ? "••••••" : `${secret.slice(0, 4)}…${secret.slice(-4)}`;
}

type WebhookForm = {
  url: string;
  events: string[];
};

const EMPTY_FORM: WebhookForm = { url: "", events: [] };

export const Route = createFileRoute("/webhooks")({
  component: Webhooks,
  head: () => ({
    meta: [
      { title: "Webhooks — Karibu Dagoni" },
      {
        name: "description",
        content:
          "Webhooks sortants : abonnements aux événements métier et journal de livraison vers vos systèmes.",
      },
      { property: "og:title", content: "Webhooks — Karibu Dagoni" },
      {
        property: "og:description",
        content:
          "Webhooks sortants : abonnements aux événements métier et journal de livraison vers vos systèmes.",
      },
      { property: "og:url", content: "/webhooks" },
    ],
    links: [{ rel: "canonical", href: "/webhooks" }],
  }),
});

function Webhooks() {
  const {
    data,
    status,
    isUsingFallback,
    error,
    execute: refetch,
  } = useSafeWebhooks({
    page: 1,
    per_page: 50,
  });
  const createMutation = useCreateWebhook();
  const updateMutation = useUpdateWebhook();
  const deleteMutation = useDeleteWebhook();
  const regenerateMutation = useRegenerateWebhookSecret();

  const [isFormOpen, setIsFormOpen] = useState(false);
  const [editing, setEditing] = useState<WebhookSubscription | null>(null);
  const [form, setForm] = useState<WebhookForm>(EMPTY_FORM);
  const [formError, setFormError] = useState("");
  const [notice, setNotice] = useState("");
  const [revealedSecret, setRevealedSecret] = useState<string | null>(null);
  const [deliveriesFor, setDeliveriesFor] = useState<string | null>(null);

  const webhooks = useMemo(() => data?.data ?? [], [data]);
  const isLoading = status === "pending";

  const isPending =
    createMutation.status === "pending" ||
    updateMutation.status === "pending" ||
    deleteMutation.status === "pending" ||
    regenerateMutation.status === "pending";

  useEffect(() => {
    if (!notice && !formError) return;
    const timer = setTimeout(() => {
      setNotice("");
      setFormError("");
    }, 5000);
    return () => clearTimeout(timer);
  }, [notice, formError]);

  const openForm = (webhook?: WebhookSubscription) => {
    setEditing(webhook ?? null);
    setRevealedSecret(null);
    setForm(
      webhook
        ? {
            url: webhook.url,
            events: Array.isArray(webhook.events) ? [...webhook.events] : [],
          }
        : EMPTY_FORM,
    );
    setIsFormOpen(true);
  };

  const toggleEvent = (value: string) => {
    setForm((previous) => ({
      ...previous,
      events: previous.events.includes(value)
        ? previous.events.filter((event) => event !== value)
        : [...previous.events, value],
    }));
  };

  const submitWebhook = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    setFormError("");

    const url = form.url.trim();
    if (!url) {
      setFormError("L'URL de destination est obligatoire.");
      return;
    }
    try {
      new URL(url);
    } catch {
      setFormError("L'URL de destination n'est pas valide.");
      return;
    }
    if (form.events.length === 0) {
      setFormError("Sélectionnez au moins un événement.");
      return;
    }

    try {
      if (editing) {
        const updated = await updateMutation.execute(editing.id, { url, events: form.events });
        setNotice("Le webhook a été modifié.");
        const raw = updated as WebhookSubscription & Record<string, unknown>;
        if (typeof raw["secret"] === "string" && raw["secret"]) {
          setRevealedSecret(raw["secret"]);
        }
      } else {
        const created = await createMutation.execute({ url, events: form.events });
        setNotice("Le webhook a été créé.");
        const raw = created as WebhookSubscription & Record<string, unknown>;
        if (typeof raw["secret"] === "string" && raw["secret"]) {
          setRevealedSecret(raw["secret"]);
        }
      }
      void refetch();
    } catch (submitError) {
      setFormError(
        submitError instanceof Error
          ? submitError.message
          : "Une erreur est survenue lors de l'enregistrement.",
      );
    }
  };

  const handleDelete = async (webhook: WebhookSubscription) => {
    if (!window.confirm(`Supprimer le webhook ${webhook.url} ?`)) return;
    try {
      await deleteMutation.execute(webhook.id);
      setNotice("Le webhook a été supprimé.");
      if (deliveriesFor === webhook.id) setDeliveriesFor(null);
      void refetch();
    } catch (deleteError) {
      setNotice(deleteError instanceof Error ? deleteError.message : "Une erreur est survenue.");
    }
  };

  const handleRegenerate = async (webhook: WebhookSubscription) => {
    if (!window.confirm(`Régénérer le secret de ${webhook.url} ? L'ancien secret sera révoqué.`))
      return;
    try {
      const updated = await regenerateMutation.execute(webhook.id);
      setNotice("Le secret a été régénéré.");
      const raw = updated as WebhookSubscription & Record<string, unknown>;
      if (typeof raw["secret"] === "string" && raw["secret"]) {
        setRevealedSecret(raw["secret"]);
      }
    } catch (regenerateError) {
      setNotice(
        regenerateError instanceof Error ? regenerateError.message : "Une erreur est survenue.",
      );
    }
  };

  return (
    <AdminLayout allowedRoles={["tenant_admin"]}>
      <div className="flex w-full flex-col">
        <div className="flex flex-col gap-lg px-xl py-lg">
          <div className="mb-sm flex items-end justify-between">
            <div className="flex flex-col gap-xs">
              <h1 className="font-display-lg text-display-lg leading-none text-on-background m-0 p-0">
                Webhooks
              </h1>
              <p className="font-body-lg text-body-lg text-on-surface-variant m-0 max-w-2xl p-0">
                Poussez les événements métier vers vos systèmes (compta, RH, supervision) avec
                signature HMAC.
              </p>
            </div>
            <button
              className="flex items-center gap-xs rounded-full bg-primary px-lg py-sm font-label-md text-label-md text-on-primary hover:bg-primary-container"
              onClick={() => openForm()}
              type="button"
            >
              <Plus className="size-5" />
              Nouveau webhook
            </button>
          </div>

          {isUsingFallback && (
            <div className="rounded-xl bg-warning-container p-md text-body-md text-on-warning-container">
              Mode démonstration : les données affichées sont temporaires car l'API n'est pas
              joignable.
            </div>
          )}

          {status === "error" && error && (
            <div className="rounded-xl bg-error-container/30 p-md text-body-md text-on-error-container">
              Impossible de charger les webhooks : {error.message}
            </div>
          )}

          {notice && (
            <div className="rounded-xl bg-secondary-fixed/30 p-md text-body-md text-on-surface">
              {notice}
            </div>
          )}

          <div className="flex flex-col rounded-xl bg-surface-container-lowest shadow-[0_4px_20px_rgba(0,0,0,0.02)]">
            <div className="overflow-x-auto">
              {isLoading ? (
                <div className="flex min-h-[12rem] items-center justify-center text-on-surface-variant">
                  Chargement des webhooks…
                </div>
              ) : webhooks.length === 0 ? (
                <div className="flex min-h-[12rem] items-center justify-center text-on-surface-variant">
                  Aucun webhook configuré.
                </div>
              ) : (
                <table className="w-full text-left">
                  <thead>
                    <tr className="border-b border-surface-container-highest">
                      <th className="px-md py-md font-label-md text-label-md text-on-surface-variant">
                        URL de destination
                      </th>
                      <th className="px-md py-md font-label-md text-label-md text-on-surface-variant">
                        Événements
                      </th>
                      <th className="px-md py-md font-label-md text-label-md text-on-surface-variant">
                        Secret
                      </th>
                      <th className="px-md py-md text-right font-label-md text-label-md text-on-surface-variant">
                        Actions
                      </th>
                    </tr>
                  </thead>
                  <tbody>
                    {webhooks.map((webhook) => {
                      const raw = webhook as WebhookSubscription & Record<string, unknown>;
                      const secret = typeof raw["secret"] === "string" ? raw["secret"] : "";
                      return (
                        <tr
                          key={webhook.id}
                          className="border-b border-surface-container-high last:border-b-0"
                        >
                          <td className="px-md py-md font-body-md text-body-md text-on-surface">
                            {webhook.url}
                          </td>
                          <td className="px-md py-md">
                            <div className="flex flex-wrap gap-xs">
                              {(webhook.events ?? []).map((event) => (
                                <span
                                  key={event}
                                  className="rounded-full bg-primary/15 px-sm py-xs font-caption text-caption text-primary"
                                >
                                  {eventLabel(event)}
                                </span>
                              ))}
                            </div>
                          </td>
                          <td className="px-md py-md font-caption text-caption text-on-surface-variant">
                            {secret ? maskSecret(secret) : "—"}
                          </td>
                          <td className="px-md py-md">
                            <div className="flex justify-end gap-xs">
                              <button
                                aria-label="Modifier le webhook"
                                className="rounded-full p-xs text-on-surface-variant hover:bg-surface-container-high hover:text-primary"
                                onClick={() => openForm(webhook)}
                                title="Modifier"
                                type="button"
                              >
                                <Pencil className="size-5" />
                              </button>
                              <button
                                aria-label="Régénérer le secret"
                                className="rounded-full p-xs text-on-surface-variant hover:bg-surface-container-high hover:text-primary"
                                disabled={isPending}
                                onClick={() => void handleRegenerate(webhook)}
                                title="Régénérer le secret"
                                type="button"
                              >
                                <RefreshCw className="size-5" />
                              </button>
                              <button
                                aria-label="Voir le journal de livraison"
                                className="rounded-full px-sm py-xs font-label-md text-label-md text-primary hover:bg-primary/10"
                                onClick={() =>
                                  setDeliveriesFor((current) =>
                                    current === webhook.id ? null : webhook.id,
                                  )
                                }
                                type="button"
                              >
                                Journal
                              </button>
                              <button
                                aria-label="Supprimer le webhook"
                                className="rounded-full p-xs text-error hover:bg-error-container"
                                disabled={isPending}
                                onClick={() => void handleDelete(webhook)}
                                title="Supprimer"
                                type="button"
                              >
                                <Trash2 className="size-5" />
                              </button>
                            </div>
                          </td>
                        </tr>
                      );
                    })}
                  </tbody>
                </table>
              )}
            </div>
          </div>

          {deliveriesFor && (
            <DeliveryJournal webhookId={deliveriesFor} onClose={() => setDeliveriesFor(null)} />
          )}
        </div>
      </div>

      {revealedSecret && (
        <div className="fixed inset-0 z-[70] flex items-center justify-center bg-on-surface/50 px-md py-lg backdrop-blur-sm">
          <div className="w-full max-w-lg rounded-3xl border border-glass-border-strong bg-glass-strong p-lg shadow-2xl backdrop-blur-[40px]">
            <h2 className="font-headline-md text-headline-md text-on-surface m-0">
              Secret du webhook
            </h2>
            <p className="font-body-md text-body-md text-on-surface-variant">
              Copiez-le maintenant : il ne sera plus affiché en clair par la suite.
            </p>
            <code className="block break-all rounded-lg bg-surface-container-high p-md font-mono text-body-sm text-on-surface">
              {revealedSecret}
            </code>
            <div className="mt-lg flex justify-end">
              <button
                className="rounded-full bg-primary px-lg py-sm font-label-md text-label-md text-on-primary"
                onClick={() => setRevealedSecret(null)}
                type="button"
              >
                J'ai copié le secret
              </button>
            </div>
          </div>
        </div>
      )}

      {isFormOpen && (
        <div className="fixed inset-0 z-[60] flex items-center justify-center bg-on-surface/50 px-md py-lg backdrop-blur-sm">
          <form
            className="flex max-h-full w-full max-w-2xl flex-col rounded-3xl border border-glass-border-strong bg-glass-strong p-lg shadow-2xl backdrop-blur-[40px]"
            onSubmit={(event) => void submitWebhook(event)}
          >
            <div className="mb-md flex items-start justify-between">
              <h2 className="font-headline-md text-headline-md text-on-surface m-0">
                {editing ? "Modifier le webhook" : "Nouveau webhook"}
              </h2>
              <button
                aria-label="Fermer le formulaire"
                className="rounded-full p-xs text-on-surface-variant hover:bg-surface-container-high"
                onClick={() => setIsFormOpen(false)}
                type="button"
              >
                <X className="size-5" />
              </button>
            </div>

            <label className="mb-md flex flex-col gap-xs">
              <span className="font-label-md text-label-md text-on-surface">
                URL de destination
              </span>
              <input
                className="rounded-lg bg-surface-container-low px-sm py-sm text-on-surface outline-none"
                onChange={(event) => setForm({ ...form, url: event.target.value })}
                placeholder="https://votre-si.example.com/webhooks/karibu"
                type="url"
                value={form.url}
              />
            </label>

            <fieldset className="m-0 flex flex-col gap-xs border-none p-0">
              <legend className="mb-xs font-label-md text-label-md text-on-surface">
                Événements à pousser
              </legend>
              <div className="grid grid-cols-1 gap-xs md:grid-cols-2">
                {AVAILABLE_EVENTS.map((event) => (
                  <label
                    key={event.value}
                    className="flex items-center gap-xs rounded-lg bg-surface-container-low px-sm py-xs"
                  >
                    <input
                      checked={form.events.includes(event.value)}
                      onChange={() => toggleEvent(event.value)}
                      type="checkbox"
                    />
                    <span className="font-body-md text-body-md text-on-surface">{event.label}</span>
                  </label>
                ))}
              </div>
            </fieldset>

            {formError && (
              <div className="mt-md rounded-lg bg-error-container/30 px-md py-sm text-body-md text-on-error-container">
                {formError}
              </div>
            )}

            <div className="mt-lg flex justify-end gap-sm">
              <button
                className="rounded-full px-md py-sm font-label-md text-label-md text-on-surface hover:bg-surface-container-high"
                onClick={() => setIsFormOpen(false)}
                type="button"
              >
                Annuler
              </button>
              <button
                className="rounded-full bg-primary px-lg py-sm font-label-md text-label-md text-on-primary hover:bg-primary-container disabled:opacity-50"
                disabled={isPending}
                type="submit"
              >
                {isPending ? "Enregistrement…" : editing ? "Enregistrer" : "Créer le webhook"}
              </button>
            </div>
          </form>
        </div>
      )}
    </AdminLayout>
  );
}

function DeliveryJournal({ webhookId, onClose }: { webhookId: string; onClose: () => void }) {
  const { data, status } = useSafeWebhookDeliveries(webhookId);
  const deliveries = useMemo(() => data?.data ?? [], [data]);

  return (
    <section className="flex flex-col rounded-xl bg-surface-container-lowest shadow-[0_4px_20px_rgba(0,0,0,0.02)]">
      <div className="flex items-center justify-between border-b border-surface-container-highest p-md">
        <h2 className="font-headline-md text-headline-md text-on-surface m-0">
          Journal de livraison
        </h2>
        <button
          aria-label="Fermer le journal"
          className="rounded-full p-xs text-on-surface-variant hover:bg-surface-container-high"
          onClick={onClose}
          type="button"
        >
          <X className="size-5" />
        </button>
      </div>
      <div className="overflow-x-auto">
        {status === "pending" ? (
          <div className="flex min-h-[8rem] items-center justify-center text-on-surface-variant">
            Chargement du journal…
          </div>
        ) : deliveries.length === 0 ? (
          <div className="flex min-h-[8rem] items-center justify-center text-on-surface-variant">
            Aucune livraison enregistrée.
          </div>
        ) : (
          <table className="w-full text-left">
            <thead>
              <tr className="border-b border-surface-container-highest">
                <th className="px-md py-md font-label-md text-label-md text-on-surface-variant">
                  Événement
                </th>
                <th className="px-md py-md font-label-md text-label-md text-on-surface-variant">
                  Date
                </th>
                <th className="px-md py-md text-right font-label-md text-label-md text-on-surface-variant">
                  Tentatives
                </th>
                <th className="px-md py-md text-right font-label-md text-label-md text-on-surface-variant">
                  Code HTTP
                </th>
                <th className="px-md py-md font-label-md text-label-md text-on-surface-variant">
                  Statut
                </th>
              </tr>
            </thead>
            <tbody>
              {deliveries.map((delivery) => {
                const raw = delivery as Record<string, unknown>;
                const statusKey = String(delivery.status ?? "pending");
                const deliveredAt =
                  typeof raw["delivered_at"] === "string"
                    ? (raw["delivered_at"] as string)
                    : typeof raw["created_at"] === "string"
                      ? (raw["created_at"] as string)
                      : undefined;
                const responseCode = raw["response_code"];
                return (
                  <tr
                    key={delivery.id}
                    className="border-b border-surface-container-high last:border-b-0"
                  >
                    <td className="px-md py-md font-body-md text-body-md text-on-surface">
                      {typeof raw["event"] === "string" ? eventLabel(raw["event"] as string) : "—"}
                    </td>
                    <td className="px-md py-md font-body-md text-body-md text-on-surface-variant">
                      {formatDateTime(deliveredAt)}
                    </td>
                    <td className="px-md py-md text-right font-body-md text-body-md text-on-surface-variant">
                      {typeof raw["attempts"] === "number" ? raw["attempts"] : "—"}
                    </td>
                    <td className="px-md py-md text-right font-body-md text-body-md text-on-surface-variant">
                      {typeof responseCode === "number" ? responseCode : "—"}
                    </td>
                    <td className="px-md py-md">
                      <span
                        className={`rounded-full px-sm py-xs font-caption text-caption ${DELIVERY_STATUS_CLASSES[statusKey] ?? DELIVERY_STATUS_CLASSES["pending"]}`}
                      >
                        {DELIVERY_STATUS_LABELS[statusKey] ?? statusKey}
                      </span>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        )}
      </div>
    </section>
  );
}

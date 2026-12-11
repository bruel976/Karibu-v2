import { createFileRoute } from "@tanstack/react-router";
import { useEffect, useMemo, useState } from "react";
import { AdminLayout } from "@/components/AdminLayout";
import { useSafeAuditLog, useSafeAuditLogs } from "@/api/hooks/safe-hooks";
import type { AuditLog } from "@/api/types";
import { ChevronLeft, ChevronRight, ListFilter, X } from "lucide-react";

const PER_PAGE = 25;

const ROLE_LABELS: Record<string, string> = {
  super_admin: "Super admin",
  tenant_admin: "Admin entreprise",
  employee: "Employé",
};

const ACTION_GROUPS: { label: string; actions: { value: string; label: string }[] }[] = [
  {
    label: "Authentification",
    actions: [
      { value: "auth.login", label: "Connexion" },
      { value: "auth.login_otp", label: "Connexion par code" },
      { value: "auth.login_invitation", label: "Connexion par invitation" },
      { value: "auth.login_failed", label: "Échec de connexion" },
      { value: "auth.logout", label: "Déconnexion" },
      { value: "auth.password_changed", label: "Mot de passe modifié" },
      { value: "auth.otp_failed", label: "Échec de code OTP" },
      { value: "auth.invitation_accepted", label: "Invitation acceptée" },
      { value: "auth.impersonate", label: "Impersonation d'un tenant" },
      { value: "auth.email_change_requested", label: "Changement d'e-mail demandé" },
      { value: "auth.email_change_failed", label: "Échec de changement d'e-mail" },
      { value: "auth.email_change_cancelled", label: "Changement d'e-mail annulé" },
      { value: "auth.email_changed", label: "Adresse e-mail changée" },
    ],
  },
  {
    label: "Abonnements",
    actions: [
      { value: "subscription.plan_changed", label: "Changement de forfait" },
      { value: "subscription.renewed", label: "Abonnement renouvelé" },
      { value: "subscription.suspended", label: "Abonnement suspendu" },
      { value: "subscription.reactivated", label: "Abonnement réactivé" },
    ],
  },
  {
    label: "Tenants",
    actions: [
      { value: "tenant.restored", label: "Tenant restauré" },
      { value: "tenant.anonymize", label: "Anonymisation demandée" },
      { value: "tenant.anonymized", label: "Tenant anonymisé" },
    ],
  },
  {
    label: "Plateforme",
    actions: [
      { value: "platform.settings.updated", label: "Paramètres modifiés" },
      { value: "platform.settings.test-email", label: "E-mail de test envoyé" },
    ],
  },
  {
    label: "RGPD",
    actions: [
      { value: "gdpr.exported", label: "Export de données" },
      { value: "gdpr.anonymized", label: "Données anonymisées" },
    ],
  },
];

const TARGET_TYPES: { value: string; label: string }[] = [
  { value: "subscription", label: "Abonnement" },
  { value: "tenant", label: "Tenant" },
  { value: "tenants", label: "Tenants" },
  { value: "users", label: "Utilisateurs" },
  { value: "platform_settings", label: "Paramètres plateforme" },
];

const ACTION_LABELS = new Map(
  ACTION_GROUPS.flatMap((group) => group.actions.map((action) => [action.value, action.label])),
);
const TARGET_LABELS = new Map(TARGET_TYPES.map((target) => [target.value, target.label]));

function actionLabel(action: string): string {
  // Les demandes de code portent leur canal en suffixe (email, sms…).
  if (action.startsWith("auth.otp_requested")) return "Code de connexion demandé";
  return ACTION_LABELS.get(action) ?? action;
}

function targetLabel(targetType: string | null): string {
  return (targetType && TARGET_LABELS.get(targetType)) || targetType || "—";
}

function formatDateTime(isoDate: string | undefined): string {
  if (!isoDate) return "—";
  const date = new Date(isoDate);
  if (Number.isNaN(date.getTime())) return "—";
  const pad = (value: number) => String(value).padStart(2, "0");
  return `${pad(date.getDate())}/${pad(date.getMonth() + 1)}/${date.getFullYear()} ${pad(date.getHours())}:${pad(date.getMinutes())}:${pad(date.getSeconds())}`;
}

function shortId(id: string | null | undefined): string {
  return id ? `${id.slice(0, 8)}…` : "—";
}

function actionBadgeClass(action: string): string {
  if (action.startsWith("subscription.")) return "bg-secondary-fixed text-on-secondary-fixed";
  if (action.startsWith("tenant.")) return "bg-error-container text-on-error-container";
  if (action.startsWith("platform.")) return "bg-primary/15 text-primary";
  if (action.startsWith("gdpr.")) return "bg-tertiary-fixed/40 text-on-surface";
  return "bg-surface-variant text-on-surface-variant";
}

export const Route = createFileRoute("/journal")({
  component: JournalAudit,
  head: () => ({
    meta: [
      { title: "Journal d'audit — Karibu Dagoni" },
      {
        name: "description",
        content:
          "Journal d'audit de la plateforme : connexions, modifications d'abonnements, actions administrateur et traitements RGPD.",
      },
      { property: "og:title", content: "Journal d'audit — Karibu Dagoni" },
      {
        property: "og:description",
        content:
          "Journal d'audit de la plateforme : connexions, modifications d'abonnements, actions administrateur et traitements RGPD.",
      },
      { property: "og:url", content: "/journal" },
    ],
    links: [{ rel: "canonical", href: "/journal" }],
  }),
});

function JournalAudit() {
  const [page, setPage] = useState(1);
  const [actionFilter, setActionFilter] = useState("");
  const [targetFilter, setTargetFilter] = useState("");
  const [dateFrom, setDateFrom] = useState("");
  const [dateTo, setDateTo] = useState("");
  const [selectedId, setSelectedId] = useState<string | null>(null);

  const params = useMemo(() => {
    const query: Record<string, unknown> = { page, per_page: PER_PAGE };
    if (actionFilter) query["action"] = actionFilter;
    if (targetFilter) query["target_type"] = targetFilter;
    if (dateFrom) query["du"] = `${dateFrom} 00:00:00`;
    if (dateTo) query["au"] = `${dateTo} 23:59:59`;
    return query;
  }, [page, actionFilter, targetFilter, dateFrom, dateTo]);

  // Rechargement serveur à chaque changement de filtre/page : le hook reste
  // en `immediate = false` pour éviter un double appel au montage.
  const { data, status, isUsingFallback, execute } = useSafeAuditLogs(params, false);
  const paramsKey = JSON.stringify(params);
  useEffect(() => {
    void execute();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [paramsKey]);

  const logs = useMemo(() => data?.data ?? [], [data]);
  const pagination = data?.pagination;
  const isLoading = status === "pending";

  return (
    <AdminLayout allowedRoles={["super_admin"]}>
      <div className="flex flex-col w-full">
        <div className="px-xl py-lg flex flex-col gap-lg">
          <div className="flex justify-between items-end mb-sm">
            <div className="flex flex-col gap-xs">
              <h1 className="font-display-lg text-display-lg text-on-background m-0 p-0 leading-none">
                Journal d'audit
              </h1>
              <p className="font-body-lg text-body-lg text-on-surface-variant m-0 p-0 max-w-2xl">
                Trace des actions sensibles de la plateforme : connexions, abonnements,
                impersonations et traitements RGPD.
              </p>
            </div>
          </div>

          {isUsingFallback && (
            <div className="rounded-xl bg-warning-container p-md text-body-md text-on-warning-container">
              Mode démonstration : les données affichées sont temporaires car l'API n'est pas
              joignable.
            </div>
          )}

          <div className="bg-surface-container-lowest rounded-xl shadow-[0_4px_20px_rgba(0,0,0,0.02)] flex flex-col">
            <div className="p-md flex flex-col lg:flex-row justify-between items-center gap-md border-b border-surface-container-highest">
              <div className="flex items-center gap-xs text-on-surface-variant">
                <ListFilter className="size-4" />
                <span className="font-label-md text-label-md">Filtres</span>
              </div>
              <div className="flex flex-col md:flex-row gap-sm w-full lg:w-auto">
                <select
                  aria-label="Filtrer par action"
                  className="bg-surface-container-high text-on-surface px-sm py-xs rounded-lg font-label-md text-label-md outline-none w-full md:w-auto"
                  value={actionFilter}
                  onChange={(event) => {
                    setPage(1);
                    setActionFilter(event.target.value);
                  }}
                >
                  <option value="">Toutes les actions</option>
                  {ACTION_GROUPS.map((group) => (
                    <optgroup key={group.label} label={group.label}>
                      {group.actions.map((action) => (
                        <option key={action.value} value={action.value}>
                          {action.label}
                        </option>
                      ))}
                    </optgroup>
                  ))}
                </select>
                <select
                  aria-label="Filtrer par type de cible"
                  className="bg-surface-container-high text-on-surface px-sm py-xs rounded-lg font-label-md text-label-md outline-none w-full md:w-auto"
                  value={targetFilter}
                  onChange={(event) => {
                    setPage(1);
                    setTargetFilter(event.target.value);
                  }}
                >
                  <option value="">Toutes les cibles</option>
                  {TARGET_TYPES.map((target) => (
                    <option key={target.value} value={target.value}>
                      {target.label}
                    </option>
                  ))}
                </select>
                <label className="flex items-center gap-xs bg-surface-container-high px-sm py-xs rounded-lg w-full md:w-auto">
                  <span className="font-caption text-caption text-on-surface-variant">Du</span>
                  <input
                    aria-label="Filtrer à partir de la date"
                    className="bg-transparent text-on-surface font-label-md text-label-md outline-none"
                    type="date"
                    value={dateFrom}
                    onChange={(event) => {
                      setPage(1);
                      setDateFrom(event.target.value);
                    }}
                  />
                </label>
                <label className="flex items-center gap-xs bg-surface-container-high px-sm py-xs rounded-lg w-full md:w-auto">
                  <span className="font-caption text-caption text-on-surface-variant">Au</span>
                  <input
                    aria-label="Filtrer jusqu'à la date"
                    className="bg-transparent text-on-surface font-label-md text-label-md outline-none"
                    type="date"
                    value={dateTo}
                    onChange={(event) => {
                      setPage(1);
                      setDateTo(event.target.value);
                    }}
                  />
                </label>
              </div>
            </div>
            <div className="overflow-x-auto">
              {isLoading ? (
                <div className="p-xl text-center text-body-md text-on-surface-variant">
                  Chargement du journal…
                </div>
              ) : logs.length === 0 ? (
                <div className="p-xl text-center text-body-md text-on-surface-variant">
                  Aucune entrée ne correspond aux filtres sélectionnés.
                </div>
              ) : (
                <table className="w-full text-left border-collapse">
                  <thead>
                    <tr className="bg-surface-container/50">
                      <th className="px-md py-sm font-label-md text-label-md text-on-surface-variant">
                        Horodatage
                      </th>
                      <th className="px-md py-sm font-label-md text-label-md text-on-surface-variant">
                        Action
                      </th>
                      <th className="px-md py-sm font-label-md text-label-md text-on-surface-variant">
                        Acteur
                      </th>
                      <th className="px-md py-sm font-label-md text-label-md text-on-surface-variant">
                        Cible
                      </th>
                      <th className="px-md py-sm font-label-md text-label-md text-on-surface-variant">
                        Adresse IP
                      </th>
                      <th className="px-md py-sm font-label-md text-label-md text-on-surface-variant w-20"></th>
                    </tr>
                  </thead>
                  <tbody className="font-body-md text-body-md">
                    {logs.map((log) => (
                      <tr
                        className="border-b border-surface-container-highest hover:bg-tertiary-fixed/20 transition-colors cursor-pointer"
                        key={log.id}
                        onClick={() => setSelectedId(log.id)}
                      >
                        <td className="px-md py-sm text-on-surface-variant font-variant-numeric tabular-nums whitespace-nowrap">
                          {formatDateTime(log.created_at)}
                        </td>
                        <td className="px-md py-sm">
                          <span
                            className={`inline-flex items-center gap-1 px-2 py-1 rounded-full font-caption text-caption ${actionBadgeClass(log.action)}`}
                          >
                            {actionLabel(log.action)}
                          </span>
                        </td>
                        <td className="px-md py-sm">
                          {log.actor_id ? (
                            <span className="inline-flex items-center gap-1 px-2 py-1 rounded-full font-caption text-caption bg-surface-variant text-on-surface-variant">
                              {ROLE_LABELS[log.actor_role ?? ""] ?? log.actor_role ?? "—"}
                            </span>
                          ) : (
                            <span className="italic text-on-surface-variant">Système</span>
                          )}
                        </td>
                        <td className="px-md py-sm text-on-surface">
                          {log.target_type ? (
                            <>
                              {targetLabel(log.target_type)}
                              <span className="font-caption text-caption text-on-surface-variant block">
                                {shortId(log.target_id)}
                              </span>
                            </>
                          ) : (
                            "—"
                          )}
                        </td>
                        <td className="px-md py-sm text-on-surface-variant font-variant-numeric tabular-nums">
                          {log.ip ?? "—"}
                        </td>
                        <td className="px-md py-sm text-right">
                          <button
                            aria-label="Voir le détail de l'entrée"
                            className="text-on-surface-variant hover:text-primary transition-colors p-1 rounded hover:bg-surface-container"
                            title="Voir le détail"
                            type="button"
                            onClick={(event) => {
                              event.stopPropagation();
                              setSelectedId(log.id);
                            }}
                          >
                            <ChevronRight className="size-4" />
                          </button>
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              )}
            </div>
            <div className="p-md flex flex-col gap-sm md:flex-row items-center justify-between border-t border-surface-container-highest">
              <p className="font-caption text-caption text-on-surface-variant m-0">
                Page {pagination?.current_page ?? page} sur {pagination?.last_page ?? 1} ·{" "}
                {pagination?.total ?? 0} entrée{(pagination?.total ?? 0) > 1 ? "s" : ""}
              </p>
              <div className="flex items-center gap-xs">
                <button
                  className="flex items-center gap-xs rounded-full px-md py-sm font-label-md text-label-md text-on-surface hover:bg-surface-container-high disabled:pointer-events-none disabled:opacity-40"
                  disabled={page <= 1 || isLoading}
                  onClick={() => setPage((current) => Math.max(1, current - 1))}
                  type="button"
                >
                  <ChevronLeft className="size-4" />
                  Précédent
                </button>
                <button
                  className="flex items-center gap-xs rounded-full px-md py-sm font-label-md text-label-md text-on-surface hover:bg-surface-container-high disabled:pointer-events-none disabled:opacity-40"
                  disabled={!pagination || page >= pagination.last_page || isLoading}
                  onClick={() => setPage((current) => current + 1)}
                  type="button"
                >
                  Suivant
                  <ChevronRight className="size-4" />
                </button>
              </div>
            </div>
          </div>
        </div>
      </div>

      {selectedId && (
        <AuditLogDetailModal auditId={selectedId} onClose={() => setSelectedId(null)} />
      )}
    </AdminLayout>
  );
}

function AuditLogDetailModal({ auditId, onClose }: { auditId: string; onClose: () => void }) {
  const { data, status, isUsingFallback } = useSafeAuditLog(auditId);
  const actor = data?.actor;

  return (
    <div className="fixed inset-0 z-[60] flex items-center justify-center bg-on-surface/40 px-md py-lg">
      <div className="max-h-full w-full max-w-xl overflow-y-auto rounded-2xl bg-surface p-lg shadow-2xl">
        <div className="mb-lg flex items-start justify-between gap-md">
          <div>
            <h2 className="font-headline-lg text-headline-lg text-on-surface">
              Détail de l'entrée
            </h2>
            <p className="font-body-md text-body-md text-on-surface-variant">
              {data ? actionLabel(data.action) : "Chargement…"}
            </p>
          </div>
          <button
            aria-label="Fermer le détail"
            className="rounded-full p-xs text-on-surface-variant hover:bg-surface-container"
            onClick={onClose}
            type="button"
          >
            <X className="size-5" />
          </button>
        </div>

        {isUsingFallback && (
          <div className="mb-md rounded-lg bg-warning-container p-sm text-caption text-on-warning-container">
            Mode démonstration : détail reconstitué à partir des données locales.
          </div>
        )}

        {status === "pending" || !data ? (
          <div className="p-lg text-center text-body-md text-on-surface-variant">
            Chargement du détail…
          </div>
        ) : (
          <dl className="grid grid-cols-1 gap-md md:grid-cols-2">
            <DetailField label="Horodatage" value={formatDateTime(data.created_at)} mono />
            <DetailField label="Action" value={data.action} mono />
            <DetailField
              label="Acteur"
              value={
                actor
                  ? `${typeof actor.name === "string" && actor.name ? actor.name : actor.email} (${
                      ROLE_LABELS[data.actor_role ?? ""] ?? data.actor_role ?? "—"
                    })`
                  : "Système (aucun utilisateur)"
              }
            />
            <DetailField label="Rôle de l'acteur" value={data.actor_role ?? "—"} />
            <DetailField label="Entreprise (tenant)" value={data.tenant_id ?? "—"} mono />
            <DetailField
              label="Cible"
              value={
                data.target_type
                  ? `${targetLabel(data.target_type)} · ${data.target_id ?? "—"}`
                  : "—"
              }
            />
            <DetailField label="Adresse IP" value={data.ip ?? "—"} mono />
            <DetailField label="Impersonné par" value={data.impersonated_by ?? "—"} mono />
            <DetailField label="Identifiant de l'entrée" value={data.id} mono />
          </dl>
        )}
      </div>
    </div>
  );
}

function DetailField({
  label,
  value,
  mono = false,
}: {
  label: string;
  value: string;
  mono?: boolean;
}) {
  return (
    <div className="flex flex-col gap-xs">
      <dt className="font-label-md text-label-md text-on-surface-variant">{label}</dt>
      <dd
        className={`m-0 break-all text-body-md text-on-surface ${mono ? "font-variant-numeric tabular-nums" : ""}`}
      >
        {value}
      </dd>
    </div>
  );
}

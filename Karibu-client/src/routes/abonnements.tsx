import { createFileRoute } from "@tanstack/react-router";
import { useEffect, useMemo, useState, type FormEvent } from "react";
import {
  CalendarClock,
  ChevronDown,
  CircleCheck,
  CirclePause,
  CreditCard,
  Download,
  Pencil,
  X,
  type LucideIcon,
} from "lucide-react";
import { AdminLayout } from "@/components/AdminLayout";
import {
  useSafeAdminSubscriptions,
  useSafeAdminTenants,
  useSafePlans,
} from "@/api/hooks/safe-hooks";
import { useCreateSubscription, useUpdateSubscription } from "@/api/hooks/mutations";
import {
  useSuspendTenantSubscription,
  useReactivateTenantSubscription,
} from "@/api/hooks/mutations";
import type { Subscription as ApiSubscription } from "@/api/types";

type SubscriptionStatus = "Actif" | "Suspendu" | "Expiré" | "Résilié";

type UiSubscription = {
  id: string;
  company: string;
  plan: string;
  planId: string;
  status: SubscriptionStatus;
  renewal: string;
  /** Date de fin au format AAAA-MM-JJ, vide si l'abonnement n'a pas d'échéance. */
  endsOn: string;
  monthlyPrice: number;
  tenantId: string;
};

type SubscriptionForm = {
  tenantId: string;
  planId: string;
  status: SubscriptionStatus;
  renewalDate: string;
};

const EMPTY_SUBSCRIPTION: SubscriptionForm = {
  tenantId: "",
  planId: "",
  status: "Actif",
  renewalDate: "",
};

/** Statuts du cycle de vie d'un abonnement, tels que l'API les connaît. */
const STATUS_LABELS: Record<string, SubscriptionStatus> = {
  active: "Actif",
  suspended: "Suspendu",
  expired: "Expiré",
  terminated: "Résilié",
};

const STATUS_VALUES: Record<SubscriptionStatus, string> = {
  Actif: "active",
  Suspendu: "suspended",
  Expiré: "expired",
  Résilié: "terminated",
};

function toUiSubscription(
  api: ApiSubscription | Record<string, unknown>,
  tenantNames: Map<string, string>,
): UiSubscription {
  const raw = api as ApiSubscription & Record<string, unknown>;
  const status = STATUS_LABELS[String(raw.status ?? "").toLowerCase()] ?? "Expiré";
  const endsOn = typeof raw.ends_on === "string" ? raw.ends_on.slice(0, 10) : "";
  const tenantId = typeof raw.tenant_id === "string" ? raw.tenant_id : "";
  const plan = (raw["plan"] ?? {}) as Record<string, unknown>;

  return {
    id: raw.id,
    tenantId,
    company: tenantNames.get(tenantId) ?? "Entreprise inconnue",
    plan: typeof plan["name"] === "string" ? plan["name"] : "Forfait inconnu",
    planId: typeof raw.plan_id === "string" ? raw.plan_id : "",
    status,
    endsOn,
    renewal: endsOn ? new Date(`${endsOn}T00:00:00`).toLocaleDateString("fr-FR") : "Sans échéance",
    monthlyPrice: Number(plan["monthly_price"] ?? 0) || 0,
  };
}

function toApiSubscription(form: SubscriptionForm, isCreation: boolean): Record<string, unknown> {
  return {
    ...(isCreation
      ? {
          tenant_id: form.tenantId,
          starts_on: new Date().toISOString().slice(0, 10),
        }
      : {}),
    plan_id: form.planId,
    status: STATUS_VALUES[form.status],
    ends_on: form.renewalDate || null,
  };
}

export const Route = createFileRoute("/abonnements")({
  component: Abonnements,
  head: () => ({
    meta: [
      { title: "Abonnements — Karibu Dagoni" },
      {
        name: "description",
        content:
          "Suivez les abonnements des entreprises clientes de Karibu Dagoni : renouvellements, forfaits actifs et facturation.",
      },
      { property: "og:title", content: "Abonnements — Karibu Dagoni" },
      {
        property: "og:description",
        content: "Suivi des abonnements et renouvellements des entreprises clientes.",
      },
      { property: "og:url", content: "/abonnements" },
      { property: "og:type", content: "website" },
    ],
    links: [{ rel: "canonical", href: "/abonnements" }],
  }),
});

function Abonnements() {
  const {
    data,
    status,
    isUsingFallback,
    execute: refetch,
  } = useSafeAdminSubscriptions({
    page: 1,
    per_page: 50,
  });
  const createMutation = useCreateSubscription();
  const updateMutation = useUpdateSubscription();
  const suspendMutation = useSuspendTenantSubscription();
  const reactivateMutation = useReactivateTenantSubscription();
  const { data: plansData } = useSafePlans({ page: 1, per_page: 100 });
  const { data: tenantsData } = useSafeAdminTenants({ page: 1, per_page: 100 });

  const [isFormOpen, setIsFormOpen] = useState(false);
  const [editingId, setEditingId] = useState<string | null>(null);
  const [form, setForm] = useState<SubscriptionForm>(EMPTY_SUBSCRIPTION);
  const [notice, setNotice] = useState("");
  const [query, setQuery] = useState("");
  const [statusFilter, setStatusFilter] = useState("");

  const tenants = useMemo(
    () =>
      (tenantsData?.data ?? []).map((tenant) => ({
        id: String((tenant as Record<string, unknown>)["id"]),
        name: String((tenant as Record<string, unknown>)["name"] ?? "Entreprise"),
      })),
    [tenantsData],
  );

  const subscriptions = useMemo<UiSubscription[]>(() => {
    const names = new Map(tenants.map((tenant) => [tenant.id, tenant.name]));
    return (data?.data ?? []).map((subscription) => toUiSubscription(subscription, names));
  }, [data, tenants]);

  // Une entreprise ne porte qu'un abonnement en cours : on ne propose à la
  // création que celles qui n'en ont pas.
  const tenantsWithoutSubscription = useMemo(() => {
    const subscribed = new Set(
      subscriptions
        .filter((subscription) => subscription.status !== "Résilié")
        .map((subscription) => subscription.tenantId),
    );
    return tenants.filter((tenant) => !subscribed.has(tenant.id));
  }, [tenants, subscriptions]);

  const now = new Date();
  const renewalsThisMonth = subscriptions.filter((subscription) => {
    if (subscription.status !== "Actif" || !subscription.endsOn) return false;
    const end = new Date(`${subscription.endsOn}T00:00:00`);
    return end.getFullYear() === now.getFullYear() && end.getMonth() === now.getMonth();
  }).length;
  const recurringRevenue = subscriptions
    .filter((subscription) => subscription.status === "Actif")
    .reduce((total, subscription) => total + subscription.monthlyPrice, 0);

  const planOptions = useMemo(
    () =>
      (plansData?.data ?? []).filter(
        (plan) => (plan as Record<string, unknown>)["is_active"] !== false,
      ),
    [plansData],
  );

  useEffect(() => {
    if (!notice) return;
    const timer = setTimeout(() => setNotice(""), 5000);
    return () => clearTimeout(timer);
  }, [notice]);

  const openForm = (subscription?: UiSubscription) => {
    setEditingId(subscription?.id ?? null);
    setForm(
      subscription
        ? {
            tenantId: subscription.tenantId,
            planId: subscription.planId,
            status: subscription.status,
            renewalDate: subscription.endsOn,
          }
        : EMPTY_SUBSCRIPTION,
    );
    setIsFormOpen(true);
  };

  const companyName = (tenantId: string) =>
    tenants.find((tenant) => tenant.id === tenantId)?.name ?? "l'entreprise";

  const submitSubscription = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    try {
      if (editingId) {
        await updateMutation.execute(editingId, toApiSubscription(form, false));
        setNotice(`L'abonnement de ${companyName(form.tenantId)} a été modifié.`);
      } else {
        await createMutation.execute(toApiSubscription(form, true));
        setNotice(`L'abonnement de ${companyName(form.tenantId)} a été créé.`);
      }
      setIsFormOpen(false);
      void refetch();
    } catch (error) {
      setNotice(
        error instanceof Error
          ? error.message
          : "Une erreur est survenue lors de l'enregistrement.",
      );
    }
  };

  const toggleSuspension = async (subscription: UiSubscription) => {
    if (!subscription.tenantId) {
      setNotice("Identifiant entreprise introuvable pour cet abonnement.");
      return;
    }
    const suspending = subscription.status !== "Suspendu";
    try {
      if (suspending) {
        await suspendMutation.execute(subscription.tenantId);
        setNotice(`L'abonnement de ${subscription.company} a été suspendu.`);
      } else {
        await reactivateMutation.execute(subscription.tenantId);
        setNotice(`L'abonnement de ${subscription.company} a été réactivé.`);
      }
      void refetch();
    } catch (error) {
      setNotice(
        error instanceof Error
          ? error.message
          : "Une erreur est survenue lors du changement de statut.",
      );
    }
  };

  const filteredSubscriptions = useMemo(
    () =>
      subscriptions.filter((subscription) => {
        const matchesQuery = `${subscription.company} ${subscription.plan}`
          .toLowerCase()
          .includes(query.toLowerCase());
        return matchesQuery && (!statusFilter || subscription.status === statusFilter);
      }),
    [subscriptions, query, statusFilter],
  );

  const downloadBillingCsv = () => {
    const rows = [
      ["Entreprise", "Forfait", "Statut", "Prochain renouvellement"],
      ...subscriptions.map((subscription) => [
        subscription.company,
        subscription.plan,
        subscription.status,
        subscription.renewal,
      ]),
    ];
    const csv = rows
      .map((row) => row.map((value) => `"${String(value).replaceAll('"', '""')}"`).join(","))
      .join("\n");
    const url = URL.createObjectURL(new Blob([csv], { type: "text/csv;charset=utf-8" }));
    const link = document.createElement("a");
    link.href = url;
    link.download = "facturation-abonnements.csv";
    link.click();
    URL.revokeObjectURL(url);
  };

  const isLoading =
    status === "pending" ||
    createMutation.status === "pending" ||
    updateMutation.status === "pending";

  return (
    <AdminLayout allowedRoles={["super_admin"]}>
      <div className="min-h-screen bg-transparent px-lg py-xl">
        <div className="mx-auto flex max-w-container-max flex-col gap-lg">
          <header className="flex flex-col justify-between gap-md md:flex-row md:items-end">
            <div>
              <h1 className="font-display-lg text-display-lg text-primary">
                Gestion des Abonnements
              </h1>
              <p className="mt-xs max-w-2xl font-body-lg text-body-lg text-on-surface-variant">
                Suivez les forfaits actifs, les renouvellements et la facturation de chaque
                entreprise.
              </p>
            </div>
            <button
              className="flex items-center justify-center gap-xs rounded-full border border-primary/30 bg-primary/80 px-lg py-sm font-label-md text-label-md text-on-primary shadow-lg shadow-primary/10 backdrop-blur-xl hover:bg-primary"
              onClick={() => openForm()}
              type="button"
            >
              <CreditCard className="size-5" />
              Nouvel abonnement
            </button>
          </header>

          {isUsingFallback && (
            <div className="rounded-xl bg-warning-container p-md text-body-md text-on-warning-container">
              Mode démonstration : les données affichées sont temporaires car l'API n'est pas
              joignable.
            </div>
          )}

          {notice && (
            <div className="flex items-center justify-between rounded-xl border border-secondary/20 bg-secondary/10 px-md py-sm text-body-md text-on-surface backdrop-blur-xl">
              <span>{notice}</span>
              <button
                aria-label="Fermer la notification"
                className="text-on-surface-variant"
                onClick={() => setNotice("")}
                type="button"
              >
                <X className="size-5" />
              </button>
            </div>
          )}

          <div className="grid grid-cols-1 gap-md md:grid-cols-3">
            {(
              [
                {
                  label: "Abonnements actifs",
                  value: String(subscriptions.filter((s) => s.status === "Actif").length),
                  icon: CircleCheck,
                  color: "text-secondary",
                },
                {
                  label: "Renouvellements ce mois",
                  value: String(renewalsThisMonth),
                  icon: CalendarClock,
                  color: "text-primary",
                },
                {
                  label: "Revenu récurrent",
                  value: `${recurringRevenue.toLocaleString("fr-FR")} €`,
                  icon: CreditCard,
                  color: "text-tertiary",
                },
              ] as { label: string; value: string; icon: LucideIcon; color: string }[]
            ).map(({ label, value, icon: Icon, color }) => (
              <div
                className="rounded-2xl border border-glass bg-glass p-md shadow-lg backdrop-blur-xl"
                key={label}
              >
                <div className="flex items-center justify-between">
                  <span className="font-label-md text-label-md uppercase tracking-wider text-on-surface-variant">
                    {label}
                  </span>
                  <Icon className={`size-5 ${color}`} />
                </div>
                <strong className="mt-md block font-display-lg text-display-lg text-on-surface">
                  {value}
                </strong>
              </div>
            ))}
          </div>

          <div className="flex flex-wrap gap-sm">
            <button
              className="flex items-center gap-xs rounded-full border border-glass bg-glass px-md py-sm font-label-md text-label-md text-on-surface backdrop-blur-xl hover:bg-glass-hover-strong"
              onClick={() => setStatusFilter("Suspendu")}
              type="button"
            >
              <CirclePause className="size-[18px]" />
              Voir les suspendus
            </button>
            <button
              className="flex items-center gap-xs rounded-full border border-glass bg-glass px-md py-sm font-label-md text-label-md text-on-surface backdrop-blur-xl hover:bg-glass-hover-strong"
              onClick={downloadBillingCsv}
              type="button"
            >
              <Download className="size-[18px]" />
              Exporter la facturation
            </button>
          </div>

          <section className="overflow-hidden rounded-2xl border border-glass bg-glass-faint shadow-xl backdrop-blur-[40px]">
            <div className="flex flex-col gap-sm border-b border-glass bg-glass-faint p-md md:flex-row md:items-center">
              <h2 className="font-headline-lg text-headline-lg text-on-surface">
                Abonnements des entreprises
              </h2>
              <input
                aria-label="Rechercher un abonnement"
                className="flex-1 rounded-xl border border-glass bg-glass px-md py-sm outline-none backdrop-blur-xl focus:border-primary/50 focus:ring-2 focus:ring-primary/20 md:ml-auto md:max-w-sm"
                placeholder="Rechercher une entreprise ou un forfait..."
                value={query}
                onChange={(event) => setQuery(event.target.value)}
              />
              <div className="relative shrink-0">
                <select
                  aria-label="Filtrer les abonnements par statut"
                  className="glass-select w-full rounded-xl border border-glass bg-glass px-md py-sm pr-10 outline-none backdrop-blur-xl focus:border-primary/50 focus:ring-2 focus:ring-primary/20"
                  value={statusFilter}
                  onChange={(event) => setStatusFilter(event.target.value)}
                >
                  <option value="">Tous les statuts</option>
                  <option value="Actif">Actifs</option>
                  <option value="Suspendu">Suspendus</option>
                  <option value="Expiré">Expirés</option>
                  <option value="Résilié">Résiliés</option>
                </select>
                <ChevronDown className="pointer-events-none absolute right-3 top-1/2 size-[18px] -translate-y-1/2 text-on-surface-variant" />
              </div>
            </div>
            <div className="overflow-x-auto">
              {isLoading ? (
                <div className="p-xl text-center text-body-md text-on-surface-variant">
                  Chargement des abonnements…
                </div>
              ) : filteredSubscriptions.length === 0 ? (
                <div className="p-xl text-center text-body-md text-on-surface-variant">
                  Aucun abonnement.
                </div>
              ) : (
                <table className="w-full text-left">
                  <thead className="bg-glass-faint">
                    <tr>
                      {["Entreprise", "Forfait", "Statut", "Prochain renouvellement", ""].map(
                        (heading) => (
                          <th
                            className="px-md py-sm font-label-md text-label-md text-on-surface-variant"
                            key={heading}
                          >
                            {heading}
                          </th>
                        ),
                      )}
                    </tr>
                  </thead>
                  <tbody>
                    {filteredSubscriptions.map((subscription) => (
                      <tr
                        className="border-t border-glass hover:bg-glass-hover"
                        key={subscription.id}
                      >
                        <td className="px-md py-md font-headline-md text-body-md text-on-surface">
                          {subscription.company}
                        </td>
                        <td className="px-md py-md text-body-md text-on-surface-variant">
                          {subscription.plan}
                        </td>
                        <td className="px-md py-md">
                          <span className="rounded-full bg-secondary-fixed/40 px-sm py-xs font-caption text-caption text-on-secondary-fixed">
                            {subscription.status}
                          </span>
                        </td>
                        <td className="px-md py-md text-body-md text-on-surface-variant">
                          {subscription.renewal}
                        </td>
                        <td className="px-md py-md text-right">
                          <button
                            aria-label={`Modifier l'abonnement de ${subscription.company}`}
                            className="rounded-full p-xs text-on-surface-variant hover:bg-surface-container-high hover:text-primary"
                            onClick={() => openForm(subscription)}
                            type="button"
                          >
                            <Pencil className="size-5" />
                          </button>
                          <button
                            aria-label={`${subscription.status === "Suspendu" ? "Réactiver" : "Suspendre"} l'abonnement de ${subscription.company}`}
                            className="rounded-full p-xs text-on-surface-variant hover:bg-error-container hover:text-error"
                            disabled={
                              subscription.status !== "Actif" && subscription.status !== "Suspendu"
                            }
                            onClick={() => void toggleSuspension(subscription)}
                            title={subscription.status === "Suspendu" ? "Réactiver" : "Suspendre"}
                            type="button"
                          >
                            <CirclePause className="size-5" />
                          </button>
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              )}
            </div>
          </section>
        </div>
      </div>

      {isFormOpen && (
        <div className="fixed inset-0 z-[60] flex items-center justify-center bg-on-surface/50 px-md py-lg backdrop-blur-sm">
          <form
            className="w-full max-w-2xl rounded-3xl border border-glass-border-strong bg-glass-strong p-lg shadow-2xl backdrop-blur-[40px]"
            onSubmit={submitSubscription}
          >
            <div className="mb-lg flex items-start justify-between gap-md">
              <div>
                <h2 className="font-headline-lg text-headline-lg text-on-surface">
                  {editingId ? "Modifier un abonnement" : "Créer un abonnement"}
                </h2>
                <p className="font-body-md text-body-md text-on-surface-variant">
                  Associez une entreprise à un forfait et configurez son renouvellement.
                </p>
              </div>
              <button
                aria-label="Fermer le formulaire"
                className="rounded-full p-xs text-on-surface-variant hover:bg-surface-container"
                onClick={() => setIsFormOpen(false)}
                type="button"
              >
                <X className="size-5" />
              </button>
            </div>
            <div className="grid grid-cols-1 gap-md md:grid-cols-2">
              <label className="flex flex-col gap-xs">
                <span className="font-label-md text-label-md text-on-surface">Entreprise</span>
                <select
                  className="rounded-xl border border-glass bg-glass px-sm py-sm text-body-md outline-none backdrop-blur-xl focus:border-primary"
                  disabled={Boolean(editingId)}
                  required
                  value={form.tenantId}
                  onChange={(event) => setForm({ ...form, tenantId: event.target.value })}
                >
                  <option value="">Sélectionner une entreprise</option>
                  {(editingId ? tenants : tenantsWithoutSubscription).map((tenant) => (
                    <option key={tenant.id} value={tenant.id}>
                      {tenant.name}
                    </option>
                  ))}
                </select>
              </label>
              <label className="flex flex-col gap-xs">
                <span className="font-label-md text-label-md text-on-surface">Forfait</span>
                <select
                  className="rounded-xl border border-glass bg-glass px-sm py-sm text-body-md outline-none backdrop-blur-xl focus:border-primary"
                  required
                  value={form.planId}
                  onChange={(event) => setForm({ ...form, planId: event.target.value })}
                >
                  <option value="">Sélectionner un forfait</option>
                  {planOptions.map((plan) => (
                    <option key={plan.id} value={plan.id}>
                      {plan.name}
                    </option>
                  ))}
                </select>
              </label>
              <label className="flex flex-col gap-xs md:col-span-2">
                <span className="font-label-md text-label-md text-on-surface">Statut</span>
                <select
                  className="rounded-xl border border-glass bg-glass px-sm py-sm text-body-md outline-none backdrop-blur-xl focus:border-primary"
                  value={form.status}
                  onChange={(event) =>
                    setForm({ ...form, status: event.target.value as SubscriptionStatus })
                  }
                >
                  <option>Actif</option>
                  <option>Suspendu</option>
                  <option>Expiré</option>
                  <option>Résilié</option>
                </select>
              </label>
              <label className="flex flex-col gap-xs md:col-span-2">
                <span className="font-label-md text-label-md text-on-surface">
                  Date de renouvellement
                </span>
                <input
                  className="rounded-xl border border-glass bg-glass px-sm py-sm text-body-md outline-none backdrop-blur-xl focus:border-primary"
                  required
                  type="date"
                  value={form.renewalDate}
                  onChange={(event) => setForm({ ...form, renewalDate: event.target.value })}
                />
              </label>
            </div>
            <div className="mt-lg flex justify-end gap-sm">
              <button
                className="rounded-full border border-glass bg-glass-faint px-md py-sm font-label-md text-label-md text-on-surface hover:bg-glass-hover-strong"
                onClick={() => setIsFormOpen(false)}
                type="button"
              >
                Annuler
              </button>
              <button
                className="rounded-full border border-primary/30 bg-primary/80 px-lg py-sm font-label-md text-label-md text-on-primary shadow-lg shadow-primary/10"
                type="submit"
              >
                {editingId ? "Enregistrer" : "Créer l'abonnement"}
              </button>
            </div>
          </form>
        </div>
      )}
    </AdminLayout>
  );
}

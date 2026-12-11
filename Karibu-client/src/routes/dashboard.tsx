import { createFileRoute, Link } from "@tanstack/react-router";
import { useAuth } from "@/lib/auth";
import type { ReactNode } from "react";
import {
  useSafeTenantDashboard,
  useSafeAdminDashboard,
  useSafeMRRAnalytics,
  useSafePlanDistribution,
  useSafeAdminTenants,
  useSafePlans,
} from "@/api/hooks/safe-hooks";
import { Skeleton } from "@/components/ui/skeleton";
import {
  Area,
  AreaChart,
  Bar,
  BarChart,
  CartesianGrid,
  Cell,
  Pie,
  PieChart,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from "recharts";
import { AdminLayout } from "@/components/AdminLayout";
import {
  Building,
  Building2,
  Boxes,
  ChartColumn,
  ChartLine,
  ChartPie,
  CircleCheck,
  CircleDot,
  Clock,
  CreditCard,
  Download,
  History,
  Repeat,
  TrendingUp,
  TriangleAlert,
  Users,
  type LucideIcon,
} from "lucide-react";

const materialIconMap: Record<string, LucideIcon> = {
  corporate_fare: Building,
  subscriptions: Repeat,
  inventory_2: Boxes,
  payments: CreditCard,
  trending_up: TrendingUp,
  pie_chart: ChartPie,
  business: Building2,
  schedule: Clock,
  task_alt: CircleCheck,
  group: Users,
  warning: TriangleAlert,
  show_chart: ChartLine,
  donut_large: CircleDot,
  groups: Users,
  bar_chart: ChartColumn,
  history: History,
};

const FALLBACK_RECENT_COMPANIES = [
  {
    name: "Hopital de Mamoudzou",
    plan: "Enterprise Pro",
    status: "Actif",
    renewal: "12 oct. 2026",
  },
  {
    name: "Clinique de Mamoudzou",
    plan: "Business Standard",
    status: "Actif",
    renewal: "05 févr. 2027",
  },
  { name: "Assoc. Aide aux Séniors", plan: "Starter Care", status: "Inactif", renewal: "Expiré" },
];

export const Route = createFileRoute("/dashboard")({
  component: Dashboard,
  head: () => ({
    meta: [
      { title: "Dashboard — Karibu Dagoni" },
      { name: "description", content: "Cockpit administrateur des opérations Karibu Dagoni." },
    ],
  }),
});

function Dashboard() {
  const { user } = useAuth();

  return (
    <AdminLayout>
      {user?.role === "super_admin" ? (
        <SuperAdminDashboard userName={user.name} />
      ) : (
        <TenantDashboard userName={user?.name ?? "utilisateur"} />
      )}
    </AdminLayout>
  );
}

function downloadCsv(filename: string, rows: string[][]) {
  const csv = rows
    .map((row) => row.map((value) => `"${value.replaceAll('"', '""')}"`).join(","))
    .join("\n");
  const url = URL.createObjectURL(new Blob([csv], { type: "text/csv;charset=utf-8" }));
  const link = document.createElement("a");
  link.href = url;
  link.download = filename;
  link.click();
  URL.revokeObjectURL(url);
}

function SuperAdminDashboard({ userName }: { userName: string }) {
  const { data: dashboard, status: dashboardStatus } = useSafeAdminDashboard();
  const { data: mrr } = useSafeMRRAnalytics();
  const { data: planDistribution } = useSafePlanDistribution();
  const { data: tenantsData } = useSafeAdminTenants({ page: 1, per_page: 3 });
  const { data: plansData } = useSafePlans({ page: 1, per_page: 100 });

  const isLoading = dashboardStatus === "pending";

  // Formes renvoyées par PlatformDashboardService (API Laravel).
  const tenants = dashboard?.["tenants"] as
    { total?: number; active?: number; trial?: number; suspended?: number } | undefined;
  const totalTenants = tenants?.["total"] ?? 0;
  const newThisMonth = Number(dashboard?.["new_tenants_this_month"] ?? 0);
  const activeSubscriptions = Number(dashboard?.["active_subscriptions"] ?? 0);
  const availablePlans = Number(dashboard?.["available_plans"] ?? 0);
  const mrrValue = Number(dashboard?.["mrr"] ?? 0);
  const mrrGrowth = typeof dashboard?.["mrr_growth"] === "number" ? dashboard["mrr_growth"] : null;

  const history = mrr?.["history"] as Array<{ month: string; mrr: number }> | undefined;
  const revenueByMonth = (history ?? []).map((point) => ({
    month: point.month,
    revenue: Math.round(point.mrr),
  }));

  const companyDistribution = [
    { name: "Actives", value: tenants?.["active"] ?? 0, color: "var(--color-secondary)" },
    { name: "En essai", value: tenants?.["trial"] ?? 0, color: "var(--color-primary)" },
    { name: "Suspendues", value: tenants?.["suspended"] ?? 0, color: "var(--color-outline)" },
  ];

  const distribution = planDistribution?.["distribution"] as
    Array<{ plan: string; tenants: number; share: number }> | undefined;

  const planNameById = new Map((plansData?.data ?? []).map((plan) => [plan.id, plan.name]));
  const apiTenants = (tenantsData?.data ?? []) as Array<Record<string, unknown>>;
  const recentCompanies = apiTenants.length
    ? apiTenants.slice(0, 3).map((tenant) => {
        const planId = typeof tenant["plan_id"] === "string" ? tenant["plan_id"] : undefined;
        const planValue = tenant["plan"];
        const planLabel =
          planValue && typeof planValue === "object"
            ? String((planValue as Record<string, unknown>)["name"] ?? "")
            : typeof planValue === "string"
              ? planValue
              : "";
        const rawStatus = String(tenant["status"] ?? "active").toLowerCase();
        const expiresRaw =
          typeof tenant["expires_on"] === "string"
            ? tenant["expires_on"]
            : typeof tenant["renewal"] === "string"
              ? tenant["renewal"]
              : undefined;
        return {
          name: typeof tenant["name"] === "string" ? tenant["name"] : "Entreprise",
          plan:
            (planId ? planNameById.get(planId) : undefined) ??
            (typeof tenant["plan_name"] === "string" ? tenant["plan_name"] : planLabel || "-"),
          status: rawStatus === "inactive" || rawStatus === "suspended" ? "Inactif" : "Actif",
          renewal: expiresRaw
            ? new Date(expiresRaw).toLocaleDateString("fr-FR", {
                day: "2-digit",
                month: "short",
                year: "numeric",
              })
            : "N/A",
        };
      })
    : FALLBACK_RECENT_COMPANIES;

  const planBars = (distribution ?? []).map((entry, index) => ({
    name: entry.plan,
    count: `${entry.tenants} abonnement${entry.tenants > 1 ? "s" : ""}`,
    percentage: `${entry.share}%`,
    color: ["bg-primary", "bg-secondary", "bg-tertiary"][index % 3] ?? "bg-primary",
  }));

  if (isLoading) {
    return (
      <div className="mx-auto flex max-w-container-max flex-col gap-md px-lg pb-lg">
        <Skeleton className="h-24 w-full" />
        <div className="grid grid-cols-1 gap-md sm:grid-cols-2 xl:grid-cols-4">
          <Skeleton className="h-32" />
          <Skeleton className="h-32" />
          <Skeleton className="h-32" />
          <Skeleton className="h-32" />
        </div>
        <div className="grid grid-cols-1 gap-md xl:grid-cols-12">
          <Skeleton className="xl:col-span-7 h-72" />
          <Skeleton className="xl:col-span-5 h-72" />
        </div>
      </div>
    );
  }

  return (
    <div className="mx-auto flex max-w-container-max flex-col gap-md px-lg pb-lg">
      <section className="flex flex-col justify-between gap-md md:flex-row md:items-end">
        <div>
          <p className="mb-xs text-label-md uppercase tracking-[0.14em] text-primary">
            Supervision plateforme
          </p>
          <h1 className="font-display-lg text-display-lg text-on-background">
            Bonjour, {userName}
          </h1>
          <p className="mt-xs text-body-lg text-on-surface-variant">
            Pilotez les entreprises clientes, les forfaits et les abonnements Karibu Dagoni.
          </p>
        </div>
        <button
          className="flex items-center gap-xs rounded-full bg-primary px-md py-sm text-label-md text-on-primary shadow-lg shadow-primary/10"
          onClick={() =>
            downloadCsv("rapport-super-admin.csv", [
              ["Indicateur", "Valeur"],
              ["Entreprises clientes", String(totalTenants)],
              ["Abonnements actifs", String(activeSubscriptions)],
              ["Forfaits disponibles", String(availablePlans)],
              ["Revenu récurrent", `${mrrValue.toLocaleString("fr-FR")} €`],
            ])
          }
          type="button"
        >
          <Download className="size-[18px]" />
          Exporter le rapport
        </button>
      </section>

      <section className="grid grid-cols-1 gap-md sm:grid-cols-2 xl:grid-cols-4">
        <KpiCard
          icon="corporate_fare"
          label="Entreprises clientes"
          value={String(totalTenants)}
          trend={newThisMonth > 0 ? `+${newThisMonth}` : "Stable"}
          detail={`${newThisMonth} nouvelle${newThisMonth > 1 ? "s" : ""} ce mois`}
          tone="primary"
        />
        <KpiCard
          icon="subscriptions"
          label="Abonnements actifs"
          value={String(activeSubscriptions)}
          trend={
            totalTenants > 0 ? `${Math.round((activeSubscriptions / totalTenants) * 100)} %` : "—"
          }
          detail="taux d’activation"
          tone="secondary"
        />
        <KpiCard
          icon="inventory_2"
          label="Forfaits disponibles"
          value={String(availablePlans)}
          trend="Stable"
          detail="offres commercialisées"
          tone="tertiary"
        />
        <KpiCard
          icon="payments"
          label="Revenu récurrent"
          value={`${mrrValue.toLocaleString("fr-FR")} €`}
          trend={
            mrrGrowth === null
              ? "—"
              : `${mrrGrowth > 0 ? "+" : ""}${mrrGrowth.toLocaleString("fr-FR")} %`
          }
          detail="prévision mensuelle"
          tone="primary"
        />
      </section>

      <section className="grid grid-cols-1 gap-md xl:grid-cols-12">
        <GlassCard className="xl:col-span-7">
          <ChartHeader
            title="Revenu récurrent mensuel"
            subtitle="Évolution des abonnements actifs"
            icon="trending_up"
          />
          <div className="h-56">
            <ResponsiveContainer height="100%" width="100%">
              <AreaChart
                data={revenueByMonth}
                margin={{ top: 10, right: 10, left: -20, bottom: 0 }}
              >
                <defs>
                  <linearGradient id="revenueGradient" x1="0" x2="0" y1="0" y2="1">
                    <stop offset="0%" stopColor="var(--color-secondary)" stopOpacity={0.45} />
                    <stop offset="100%" stopColor="var(--color-secondary)" stopOpacity={0} />
                  </linearGradient>
                </defs>
                <CartesianGrid stroke="var(--chart-grid)" strokeDasharray="4 4" vertical={false} />
                <XAxis
                  axisLine={false}
                  dataKey="month"
                  tick={{ fill: "var(--color-on-surface-variant)", fontSize: 12 }}
                  tickLine={false}
                />
                <YAxis
                  axisLine={false}
                  tick={{ fill: "var(--color-on-surface-variant)", fontSize: 12 }}
                  tickLine={false}
                />
                <Tooltip
                  contentStyle={{
                    background: "var(--chart-tooltip-bg)",
                    border: "1px solid var(--chart-tooltip-border)",
                    borderRadius: 12,
                    color: "var(--chart-tooltip-fg)",
                  }}
                />
                <Area
                  dataKey="revenue"
                  fill="url(#revenueGradient)"
                  stroke="var(--color-secondary)"
                  strokeWidth={3}
                  type="monotone"
                />
              </AreaChart>
            </ResponsiveContainer>
          </div>
        </GlassCard>
        <GlassCard className="xl:col-span-5">
          <ChartHeader
            title="Portefeuille entreprises"
            subtitle="Répartition par statut"
            icon="pie_chart"
          />
          <div className="flex h-56 items-center gap-md">
            <div className="h-full min-w-0 flex-1">
              <ResponsiveContainer height="100%" width="100%">
                <PieChart>
                  <Pie
                    data={companyDistribution}
                    dataKey="value"
                    cx="50%"
                    cy="50%"
                    innerRadius={58}
                    outerRadius={86}
                    paddingAngle={4}
                    stroke="none"
                  >
                    {companyDistribution.map((item) => (
                      <Cell fill={item.color} key={item.name} />
                    ))}
                  </Pie>
                  <Tooltip
                    contentStyle={{
                      background: "var(--chart-tooltip-bg)",
                      border: "1px solid var(--chart-tooltip-border)",
                      borderRadius: 12,
                      color: "var(--chart-tooltip-fg)",
                    }}
                  />
                </PieChart>
              </ResponsiveContainer>
            </div>
            <div className="flex flex-col gap-sm">
              {companyDistribution.map((item) => (
                <div
                  className="flex items-center gap-xs text-caption text-on-surface-variant"
                  key={item.name}
                >
                  <span className="h-2 w-2 rounded-full" style={{ backgroundColor: item.color }} />
                  <span>{item.name}</span>
                  <strong className="ml-auto text-on-surface">{item.value}</strong>
                </div>
              ))}
            </div>
          </div>
        </GlassCard>
      </section>

      <section className="grid grid-cols-1 gap-md xl:grid-cols-12">
        <GlassCard className="xl:col-span-7">
          <ChartHeader
            title="Dernières entreprises"
            subtitle="Suivi du portefeuille client"
            icon="business"
            action="Voir les entreprises"
            actionTo="/entreprises"
          />
          <div className="mt-md flex flex-col gap-sm">
            {recentCompanies.map((company) => (
              <div
                className="flex items-center gap-sm rounded-xl border border-glass bg-glass-faint p-sm"
                key={company.name}
              >
                <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-primary/15 text-primary">
                  <Building className="size-5" />
                </div>
                <div className="min-w-0 flex-1">
                  <p className="truncate text-label-md text-on-surface">{company.name}</p>
                  <p className="text-caption text-on-surface-variant">{company.plan}</p>
                </div>
                <div className="text-right">
                  <StatusBadge
                    label={company.status}
                    tone={company.status === "Actif" ? "success" : "error"}
                  />
                  <p className="mt-xs text-caption text-on-surface-variant">{company.renewal}</p>
                </div>
              </div>
            ))}
          </div>
        </GlassCard>
        <GlassCard className="xl:col-span-5">
          <ChartHeader
            title="Gestion des forfaits"
            subtitle="Offres les plus souscrites"
            icon="inventory_2"
          />
          <div className="mt-md flex flex-col gap-md">
            {planBars.map((plan) => (
              <div key={plan.name}>
                <div className="flex items-center justify-between text-body-md">
                  <span className="text-on-surface">{plan.name}</span>
                  <span className="text-caption text-on-surface-variant">{plan.count}</span>
                </div>
                <div className="mt-xs h-2 rounded-full bg-glass-strong">
                  <div
                    className={`h-full rounded-full ${plan.color}`}
                    style={{ width: plan.percentage }}
                  />
                </div>
              </div>
            ))}
          </div>
        </GlassCard>
      </section>
    </div>
  );
}

function TenantDashboard({ userName }: { userName: string }) {
  const { data: dashboard, status } = useSafeTenantDashboard();
  const isLoading = status === "pending";

  // Formes renvoyées par TenantService::dashboard() (API Laravel).
  const minutesThisMonth = Number(dashboard?.["minutes_this_month"] ?? 0);
  const sessions = dashboard?.["sessions"] as { total?: number; completed?: number } | undefined;
  const sessionsTotal = sessions?.["total"] ?? 0;
  const sessionsCompleted = sessions?.["completed"] ?? 0;
  const employees = Number(dashboard?.["employees"] ?? 0);
  const anomalies = Number(dashboard?.["anomalies"] ?? 0);

  const weeklyHours =
    (dashboard?.["weekly_hours"] as Array<{ day: string; hours: number }> | undefined) ?? [];
  const weeklySessions =
    (dashboard?.["weekly_sessions"] as
      Array<{ day: string; completed: number; planned: number }> | undefined) ?? [];
  const interventions = weeklySessions.map((day) => ({
    day: day.day,
    completed: day.completed,
    planned: day.planned,
  }));

  const rawStatuses = (dashboard?.["status_distribution"] ?? {}) as Record<string, unknown>;
  const statusDistribution = [
    {
      name: "Terminés",
      value: Number(rawStatuses["completed"] ?? 0),
      color: "var(--color-secondary)",
    },
    {
      name: "En cours",
      value: Number(rawStatuses["in_progress"] ?? 0),
      color: "var(--color-primary)",
    },
    { name: "Anomalies", value: Number(rawStatuses["anomaly"] ?? 0), color: "var(--color-error)" },
    {
      name: "Non commencés",
      value: Number(rawStatuses["not_started"] ?? 0),
      color: "var(--color-outline)",
    },
  ];
  const statusTotal = statusDistribution.reduce((sum, item) => sum + item.value, 0);

  const sessionStatusLabels: Record<string, { label: string; tone: string }> = {
    completed: { label: "Complet", tone: "success" },
    in_progress: { label: "En cours", tone: "info" },
    anomaly: { label: "Anomalie", tone: "error" },
    not_started: { label: "Non commencé", tone: "error" },
  };
  const recentPointages =
    (dashboard?.["recent_sessions"] as
      | Array<{ employee: string; beneficiary: string | null; time: string | null; status: string }>
      | undefined) ?? [];
  const recentRows = recentPointages.map((session) => ({
    employee: session.employee,
    beneficiary: session.beneficiary ?? "—",
    time: session.time ?? "—",
    status: sessionStatusLabels[session.status]?.label ?? session.status,
    tone: sessionStatusLabels[session.status]?.tone ?? "info",
  }));

  const teamToday =
    (dashboard?.["team_today"] as
      Array<{ name: string; area: string | null; state: string }> | undefined) ?? [];
  const team = teamToday.map((member, index) => ({
    initials: member.name
      .split(" ")
      .map((part) => part[0])
      .slice(0, 2)
      .join("")
      .toUpperCase(),
    name: member.name,
    area: member.area ?? "—",
    state: member.state,
    color: [
      "bg-primary/20 text-primary",
      "bg-secondary/20 text-secondary",
      "bg-tertiary/20 text-tertiary",
    ][index % 3],
  }));

  const today = new Date().toLocaleDateString("fr-FR", {
    day: "numeric",
    month: "long",
    year: "numeric",
  });

  if (isLoading) {
    return (
      <div className="mx-auto flex max-w-container-max flex-col gap-md px-lg pb-lg">
        <Skeleton className="h-24 w-full" />
        <div className="grid grid-cols-1 gap-md sm:grid-cols-2 xl:grid-cols-4">
          <Skeleton className="h-32" />
          <Skeleton className="h-32" />
          <Skeleton className="h-32" />
          <Skeleton className="h-32" />
        </div>
        <div className="grid grid-cols-1 gap-md xl:grid-cols-12">
          <Skeleton className="xl:col-span-6 h-72" />
          <Skeleton className="xl:col-span-3 h-72" />
          <Skeleton className="xl:col-span-3 h-72" />
        </div>
      </div>
    );
  }

  return (
    <div className="mx-auto flex max-w-container-max flex-col gap-md px-lg pb-lg">
      <section className="flex flex-col justify-between gap-md md:flex-row md:items-end">
        <div>
          <p className="mb-xs text-label-md uppercase tracking-[0.14em] text-primary">
            Vue globale
          </p>
          <h1 className="font-display-lg text-display-lg text-on-background">
            Bonjour, {userName}
          </h1>
          <p className="mt-xs text-body-lg text-on-surface-variant">
            Suivez l’activité terrain et les indicateurs clés du {today}.
          </p>
        </div>
        <div className="flex gap-sm">
          <button
            className="flex items-center gap-xs rounded-full bg-primary px-md py-sm text-label-md text-on-primary shadow-lg shadow-primary/10"
            onClick={() =>
              downloadCsv("rapport-operations.csv", [
                ["Indicateur", "Valeur"],
                ["Heures effectuées", `${Math.round(minutesThisMonth / 60)} h`],
                ["Interventions", `${sessionsCompleted} / ${sessionsTotal}`],
                ["Équipe active", String(employees)],
                ["Anomalies", String(anomalies)],
              ])
            }
            type="button"
          >
            <Download className="size-[18px]" />
            Exporter
          </button>
        </div>
      </section>

      <section className="grid grid-cols-1 gap-md sm:grid-cols-2 xl:grid-cols-4">
        <KpiCard
          icon="schedule"
          label="Heures effectuées"
          value={`${Math.round(minutesThisMonth / 60)} h`}
          trend={minutesThisMonth > 0 ? "Ce mois" : "—"}
          detail="heures pointées ce mois"
          tone="primary"
        />
        <KpiCard
          icon="task_alt"
          label="Interventions"
          value={`${sessionsCompleted} / ${sessionsTotal}`}
          trend={
            sessionsTotal > 0 ? `${Math.round((sessionsCompleted / sessionsTotal) * 100)} %` : "—"
          }
          detail="taux de complétion"
          tone="secondary"
        />
        <KpiCard
          icon="group"
          label="Équipe active"
          value={String(employees)}
          trend="—"
          detail="employés rattachés"
          tone="tertiary"
        />
        <KpiCard
          icon="warning"
          label="Anomalies"
          value={String(anomalies)}
          trend={anomalies > 0 ? "À traiter" : "Aucune"}
          detail="anomalies ce mois"
          tone="error"
        />
      </section>

      <section className="grid grid-cols-1 gap-md xl:grid-cols-12">
        <GlassCard className="xl:col-span-6">
          <ChartHeader
            title="Heures cette semaine"
            subtitle="Volume d’heures pointées par jour"
            icon="show_chart"
          />
          <div className="h-56">
            <ResponsiveContainer height="100%" width="100%">
              <AreaChart data={weeklyHours} margin={{ top: 10, right: 10, left: -20, bottom: 0 }}>
                <defs>
                  <linearGradient id="hoursGradient" x1="0" x2="0" y1="0" y2="1">
                    <stop offset="0%" stopColor="var(--color-primary)" stopOpacity={0.5} />
                    <stop offset="100%" stopColor="var(--color-primary)" stopOpacity={0} />
                  </linearGradient>
                </defs>
                <CartesianGrid stroke="var(--chart-grid)" strokeDasharray="4 4" vertical={false} />
                <XAxis
                  axisLine={false}
                  dataKey="day"
                  tick={{ fill: "var(--color-on-surface-variant)", fontSize: 12 }}
                  tickLine={false}
                />
                <YAxis
                  axisLine={false}
                  tick={{ fill: "var(--color-on-surface-variant)", fontSize: 12 }}
                  tickLine={false}
                />
                <Tooltip
                  contentStyle={{
                    background: "var(--chart-tooltip-bg)",
                    border: "1px solid var(--chart-tooltip-border)",
                    borderRadius: 12,
                    color: "var(--chart-tooltip-fg)",
                  }}
                />
                <Area
                  dataKey="hours"
                  fill="url(#hoursGradient)"
                  stroke="var(--color-primary)"
                  strokeWidth={3}
                  type="monotone"
                />
              </AreaChart>
            </ResponsiveContainer>
          </div>
        </GlassCard>

        <GlassCard className="xl:col-span-3">
          <ChartHeader
            title="Statut des pointages"
            subtitle="Répartition du mois"
            icon="donut_large"
          />
          <div className="flex h-56 items-center gap-md">
            <div className="h-full min-w-0 flex-1">
              <ResponsiveContainer height="100%" width="100%">
                <PieChart>
                  <Pie
                    data={statusDistribution}
                    dataKey="value"
                    cx="50%"
                    cy="50%"
                    innerRadius={62}
                    outerRadius={94}
                    paddingAngle={4}
                    stroke="none"
                  >
                    {statusDistribution.map((item) => (
                      <Cell fill={item.color} key={item.name} />
                    ))}
                  </Pie>
                  <Tooltip
                    contentStyle={{
                      background: "var(--chart-tooltip-bg)",
                      border: "1px solid var(--chart-tooltip-border)",
                      borderRadius: 12,
                      color: "var(--chart-tooltip-fg)",
                    }}
                  />
                </PieChart>
              </ResponsiveContainer>
            </div>
            <div className="flex flex-col gap-sm">
              {statusDistribution.map((item) => (
                <div
                  className="flex items-center gap-xs text-caption text-on-surface-variant"
                  key={item.name}
                >
                  <span className="h-2 w-2 rounded-full" style={{ backgroundColor: item.color }} />
                  <span>{item.name}</span>
                  <strong className="ml-auto text-on-surface">
                    {statusTotal > 0 ? Math.round((item.value / statusTotal) * 100) : 0}%
                  </strong>
                </div>
              ))}
            </div>
          </div>
        </GlassCard>
        <GlassCard className="xl:col-span-3">
          <ChartHeader
            title="Équipe sur le terrain"
            subtitle="Disponibilité en temps réel"
            icon="groups"
          />
          <div className="mt-md flex flex-col gap-sm">
            {team.map((member) => (
              <div
                className="flex items-center gap-sm rounded-xl border border-glass bg-glass-faint p-sm"
                key={member.name}
              >
                <div
                  className={`flex h-10 w-10 items-center justify-center rounded-full text-label-md ${member.color}`}
                >
                  {member.initials}
                </div>
                <div className="min-w-0 flex-1">
                  <p className="truncate text-label-md text-on-surface">{member.name}</p>
                  <p className="text-caption text-on-surface-variant">{member.area}</p>
                </div>
                <span className="text-right text-caption text-on-surface-variant">
                  {member.state}
                </span>
              </div>
            ))}
          </div>
          <Link
            className="mt-md w-full rounded-full border border-primary/20 bg-primary/10 py-sm text-label-md text-primary hover:bg-primary/20"
            to="/equipe"
          >
            Voir toute l’équipe
          </Link>
        </GlassCard>
      </section>

      <section className="grid grid-cols-1 gap-md xl:grid-cols-12">
        <GlassCard className="xl:col-span-7">
          <ChartHeader
            title="Interventions planifiées"
            subtitle="Réalisées versus prévues"
            icon="bar_chart"
          />
          <div className="h-52">
            <ResponsiveContainer height="100%" width="100%">
              <BarChart
                data={interventions}
                barGap={6}
                margin={{ top: 10, right: 10, left: -20, bottom: 0 }}
              >
                <CartesianGrid stroke="var(--chart-grid)" strokeDasharray="4 4" vertical={false} />
                <XAxis
                  axisLine={false}
                  dataKey="day"
                  tick={{ fill: "var(--color-on-surface-variant)", fontSize: 12 }}
                  tickLine={false}
                />
                <YAxis
                  axisLine={false}
                  tick={{ fill: "var(--color-on-surface-variant)", fontSize: 12 }}
                  tickLine={false}
                />
                <Tooltip
                  contentStyle={{
                    background: "var(--chart-tooltip-bg)",
                    border: "1px solid var(--chart-tooltip-border)",
                    borderRadius: 12,
                    color: "var(--chart-tooltip-fg)",
                  }}
                />
                <Bar dataKey="planned" fill="var(--chart-planned)" radius={[5, 5, 0, 0]} />
                <Bar dataKey="completed" fill="var(--color-secondary)" radius={[5, 5, 0, 0]} />
              </BarChart>
            </ResponsiveContainer>
          </div>
          <div className="mt-sm flex gap-md text-caption text-on-surface-variant">
            <span className="flex items-center gap-xs">
              <i className="h-2 w-2 rounded-full bg-secondary" />
              Réalisées
            </span>
            <span className="flex items-center gap-xs">
              <i className="h-2 w-2 rounded-full bg-outline" />
              Prévues
            </span>
          </div>
        </GlassCard>

        <GlassCard className="xl:col-span-5">
          <ChartHeader
            title="Derniers pointages"
            subtitle="Activité terrain la plus récente"
            icon="history"
            action="Voir tous les pointages"
            actionTo="/pointages"
          />
          <div className="mt-md overflow-x-auto">
            <table className="w-full min-w-[620px] text-left">
              <thead className="text-caption text-on-surface-variant">
                <tr>
                  <th className="px-sm py-sm font-medium">Employé</th>
                  <th className="px-sm py-sm font-medium">Bénéficiaire</th>
                  <th className="px-sm py-sm font-medium">Heure</th>
                  <th className="px-sm py-sm text-right font-medium">Statut</th>
                </tr>
              </thead>
              <tbody>
                {recentRows.map((item) => (
                  <tr
                    className="border-t border-glass text-body-md hover:bg-glass-hover"
                    key={`${item.employee}-${item.time}`}
                  >
                    <td className="px-sm py-md text-on-surface">{item.employee}</td>
                    <td className="px-sm py-md text-on-surface-variant">{item.beneficiary}</td>
                    <td className="px-sm py-md text-on-surface-variant">{item.time}</td>
                    <td className="px-sm py-md text-right">
                      <StatusBadge label={item.status} tone={item.tone} />
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </GlassCard>
      </section>
    </div>
  );
}

function GlassCard({ children, className = "" }: { children: ReactNode; className?: string }) {
  return (
    <div className={`rounded-2xl bg-surface-container-lowest p-md ${className}`}>{children}</div>
  );
}

function ChartHeader({
  title,
  subtitle,
  icon,
  action,
  actionTo,
}: {
  title: string;
  subtitle: string;
  icon: string;
  action?: string;
  actionTo?: "/entreprises" | "/pointages";
}) {
  const Icon = materialIconMap[icon] ?? Building;
  return (
    <div className="flex flex-wrap items-start justify-between gap-sm">
      <div className="flex min-w-0 items-start gap-sm">
        <Icon className="rounded-xl bg-primary/10 p-sm text-primary size-5" />
        <div>
          <h2 className="text-headline-md font-headline-md text-on-surface">{title}</h2>
          <p className="mt-xs text-caption text-on-surface-variant">{subtitle}</p>
        </div>
      </div>
      {action && actionTo ? (
        <Link className="text-caption text-primary hover:text-primary/70" to={actionTo}>
          {action}
        </Link>
      ) : action ? (
        <span className="text-caption text-primary">{action}</span>
      ) : null}
    </div>
  );
}

function KpiCard({
  icon,
  label,
  value,
  trend,
  detail,
  tone,
}: {
  icon: string;
  label: string;
  value: string;
  trend: string;
  detail: string;
  tone: "primary" | "secondary" | "tertiary" | "error";
}) {
  const toneClasses = {
    primary: "bg-primary/15 text-primary",
    secondary: "bg-secondary/15 text-secondary",
    tertiary: "bg-tertiary/15 text-tertiary",
    error: "bg-error/15 text-error",
  };
  const Icon = materialIconMap[icon] ?? Building;
  return (
    <div className="rounded-2xl bg-surface-container-lowest p-sm">
      <div className="flex items-start justify-between">
        <Icon className={`rounded-xl p-sm size-5 ${toneClasses[tone]}`} />
        <span className={`rounded-full px-sm py-xs text-micro ${toneClasses[tone]}`}>{trend}</span>
      </div>
      <p className="mt-md text-caption text-on-surface-variant">{label}</p>
      <strong className="mt-xs block text-headline-lg font-headline-lg text-on-surface">
        {value}
      </strong>
      <p className="mt-xs text-caption text-on-surface-variant">{detail}</p>
    </div>
  );
}

function StatusBadge({ label, tone }: { label: string; tone: string }) {
  const classes =
    tone === "success"
      ? "bg-secondary/15 text-secondary"
      : tone === "error"
        ? "bg-error/15 text-error"
        : "bg-primary/15 text-primary";
  return <span className={`rounded-full px-sm py-xs text-micro ${classes}`}>{label}</span>;
}

import { createFileRoute } from "@tanstack/react-router";
import { useEffect, useMemo, useState, type FormEvent } from "react";
import { CircleCheck, Download, Pencil, Plus, Star, Trash2, X } from "lucide-react";
import { AdminLayout } from "@/components/AdminLayout";
import { useSafeAdminDashboard, useSafeAdminTenants, useSafePlans } from "@/api/hooks/safe-hooks";
import { useKaribuApi } from "@/api/react-provider";
import { useCreatePlan, useUpdatePlan, useDeletePlan } from "@/api/hooks/mutations";
import type { Plan as ApiPlan, PlanCreateRequest } from "@/api/types";

type UiPlan = {
  id: string;
  name: string;
  /** Prix mensuel en euros ; vide pour un forfait sur devis (0 € en base). */
  price: string;
  description: string;
  options: string[];
  activeCompanies?: number | undefined;
};

type PlanForm = {
  name: string;
  price: string;
  description: string;
};

const EMPTY_PLAN: PlanForm = {
  name: "",
  price: "",
  description: "",
};

/** Options du catalogue commercial : ce qu'un forfait donne le droit d'utiliser. */
const OPTION_LABELS: Record<string, string> = {
  pdf_export: "Export PDF des rapports",
  advanced_reports: "Rapports avancés",
  geolocation: "Géolocalisation des pointages",
  sms: "Notifications SMS",
  api_access: "Accès API",
};

const OPTION_SLUGS = Object.keys(OPTION_LABELS);

function optionLabel(slug: string): string {
  return OPTION_LABELS[slug] ?? slug;
}

function slugify(name: string): string {
  return name
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "")
    .slice(0, 50);
}

function toUiPlan(
  apiPlan: ApiPlan,
  options: string[],
  activeCompanies: number | undefined,
): UiPlan {
  const raw = apiPlan as ApiPlan & Record<string, unknown>;
  const monthly = Number(raw["monthly_price"] ?? 0);

  return {
    id: raw.id,
    name: raw.name,
    price: monthly > 0 ? String(monthly) : "",
    description: typeof raw["description"] === "string" ? raw["description"] : "",
    options,
    activeCompanies,
  };
}

function toApiPlan(form: PlanForm, id: string): PlanCreateRequest {
  return {
    id,
    name: form.name.trim(),
    monthly_price: form.price ? Number(form.price) : 0,
    description: form.description.trim() || null,
  };
}

function formatPrice(value: string): string {
  if (!value) return "Sur devis";
  return `${Number(value).toLocaleString("fr-FR")} €`;
}

export const Route = createFileRoute("/forfaits")({
  component: Forfaits,
  head: () => ({
    meta: [
      { title: "Gestion des Forfaits — Karibu Dagoni" },
      {
        name: "description",
        content:
          "Configurez les offres d'abonnement, plafonds d'utilisateurs et tarifications pour les structures partenaires.",
      },
      { property: "og:title", content: "Gestion des Forfaits — Karibu Dagoni" },
      {
        property: "og:description",
        content:
          "Configurez les offres d'abonnement, plafonds d'utilisateurs et tarifications pour les structures partenaires.",
      },
      { property: "og:url", content: "/forfaits" },
    ],
    links: [{ rel: "canonical", href: "/forfaits" }],
  }),
});

function Forfaits() {
  const {
    data,
    status,
    isUsingFallback,
    execute: refetch,
  } = useSafePlans({ page: 1, per_page: 50 });
  const karibuApi = useKaribuApi();
  const { data: tenantsData } = useSafeAdminTenants({ page: 1, per_page: 100 });
  const { data: dashboard } = useSafeAdminDashboard();
  const createMutation = useCreatePlan();
  const updateMutation = useUpdatePlan();
  const deleteMutation = useDeletePlan();

  const [isFormOpen, setIsFormOpen] = useState(false);
  const [editingId, setEditingId] = useState<string | null>(null);
  const [form, setForm] = useState<PlanForm>(EMPTY_PLAN);
  const [notice, setNotice] = useState("");

  const [optionsByPlan, setOptionsByPlan] = useState<Record<string, string[]>>({});

  useEffect(() => {
    let cancelled = false;
    const apiPlans = data?.data ?? [];
    void Promise.all(
      apiPlans.map(async (plan) => {
        try {
          const result = (await karibuApi.plans.getPlanOptions(plan.id)) as unknown;
          const list = Array.isArray(result)
            ? result
            : ((result as { data?: unknown[] } | null)?.data ?? []);
          const slugs = list.map((item) =>
            typeof item === "string" ? item : String((item as { slug?: string }).slug ?? ""),
          );
          return [plan.id, slugs.filter(Boolean)] as const;
        } catch {
          return [plan.id, [] as string[]] as const;
        }
      }),
    ).then((entries) => {
      if (!cancelled) setOptionsByPlan(Object.fromEntries(entries));
    });
    return () => {
      cancelled = true;
    };
  }, [data, karibuApi]);

  const companiesByPlan = useMemo(() => {
    const counts: Record<string, number> = {};
    for (const tenant of tenantsData?.data ?? []) {
      const planId = String((tenant as Record<string, unknown>)["plan_id"] ?? "");
      if (planId) counts[planId] = (counts[planId] ?? 0) + 1;
    }
    return counts;
  }, [tenantsData]);

  const plans = useMemo<UiPlan[]>(
    () =>
      (data?.data ?? [])
        .map((plan) => toUiPlan(plan, optionsByPlan[plan.id] ?? [], companiesByPlan[plan.id] ?? 0))
        // Grille croissante ; les forfaits sur devis (prix nul) en dernier.
        .sort(
          (a, b) =>
            (Number(a.price) || Number.MAX_SAFE_INTEGER) -
            (Number(b.price) || Number.MAX_SAFE_INTEGER),
        ),
    [data, optionsByPlan, companiesByPlan],
  );

  const mrr = Number((dashboard as Record<string, unknown> | undefined)?.["mrr"] ?? 0) || 0;

  useEffect(() => {
    if (!notice) return;
    const timer = setTimeout(() => setNotice(""), 5000);
    return () => clearTimeout(timer);
  }, [notice]);

  const openPlanForm = (plan?: UiPlan) => {
    setEditingId(plan?.id ?? null);
    setForm(
      plan
        ? {
            name: plan.name,
            price: plan.price,
            description: plan.description,
          }
        : EMPTY_PLAN,
    );
    setIsFormOpen(true);
  };

  const submitPlan = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    try {
      if (editingId) {
        await updateMutation.execute(editingId, toApiPlan(form, editingId));
        setNotice(`Le forfait ${form.name} a été modifié avec succès.`);
      } else {
        await createMutation.execute(toApiPlan(form, slugify(form.name)));
        setNotice(`Le forfait ${form.name} a été créé avec succès.`);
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

  const handleDelete = async (plan: UiPlan) => {
    if (!window.confirm(`Supprimer le forfait « ${plan.name} » ? Cette action est définitive.`)) {
      return;
    }
    try {
      await deleteMutation.execute(plan.id);
      setNotice(`Le forfait ${plan.name} a été supprimé.`);
      void refetch();
    } catch (error) {
      setNotice(
        error instanceof Error ? error.message : "Une erreur est survenue lors de la suppression.",
      );
    }
  };

  const exportPlansCsv = () => {
    const csv = [
      ["Forfait", "Prix mensuel", "Options incluses"],
      ...plans.map((plan) => [
        plan.name,
        formatPrice(plan.price),
        plan.options.map(optionLabel).join(" ; ") || "Aucune",
      ]),
    ]
      .map((row) => row.map((value) => `"${String(value).replaceAll('"', '""')}"`).join(","))
      .join("\n");
    const url = URL.createObjectURL(new Blob([csv], { type: "text/csv;charset=utf-8" }));
    const link = document.createElement("a");
    link.href = url;
    link.download = "forfaits.csv";
    link.click();
    URL.revokeObjectURL(url);
  };

  const isLoading =
    status === "pending" ||
    createMutation.status === "pending" ||
    updateMutation.status === "pending" ||
    deleteMutation.status === "pending";

  const planRows = plans.length > 0 ? plans : [];
  const highlightedIndex = planRows.findIndex((p) => p.id === "pro");

  return (
    <AdminLayout allowedRoles={["super_admin"]}>
      <div className="flex w-full flex-col relative">
        <div className="absolute inset-0 overflow-hidden pointer-events-none -z-10">
          <div className="absolute -top-40 -right-40 w-96 h-96 bg-primary-fixed/30 rounded-full blur-3xl opacity-50 mix-blend-multiply"></div>
          <div className="absolute top-1/3 -left-20 w-72 h-72 bg-secondary-fixed/20 rounded-full blur-3xl opacity-50 mix-blend-multiply"></div>
        </div>
        <div className="px-lg py-lg space-y-xl max-w-container-max mx-auto w-full">
          <div className="grid grid-cols-12 gap-gutter">
            <div className="col-span-12 md:col-span-7 lg:col-span-8 flex flex-col justify-end pb-sm">
              <h1 className="font-display-lg text-display-lg text-primary mb-xs">
                Gestion des Forfaits
              </h1>
              <p className="font-body-lg text-body-lg text-on-surface-variant max-w-2xl">
                Configurez les offres d'abonnement, les options incluses dans chacune et les
                tarifications pour les structures partenaires.
              </p>
            </div>
            <div className="col-span-12 md:col-span-5 lg:col-span-4 flex flex-col gap-sm justify-end">
              <div className="bg-surface-container-low rounded-xl p-sm shadow-sm flex items-center justify-between">
                <div>
                  <span className="block font-caption text-caption text-outline uppercase tracking-wider mb-base">
                    Revenu Mensuel Récurrent
                  </span>
                  <span className="font-headline-lg text-headline-lg text-on-surface">
                    {mrr.toLocaleString("fr-FR")} €
                  </span>
                </div>
              </div>
            </div>
            <div className="col-span-12 flex justify-end">
              <button
                className="flex items-center gap-xs rounded-full bg-primary px-lg py-sm font-label-md text-label-md text-on-primary hover:bg-primary-container"
                onClick={() => openPlanForm()}
                type="button"
              >
                <Plus className="size-5" />
                Nouveau forfait
              </button>
            </div>
            {notice && (
              <div className="col-span-12 flex items-center justify-between rounded-lg bg-secondary-fixed/30 px-md py-sm text-body-md text-on-surface">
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
            {isUsingFallback && (
              <div className="col-span-12 rounded-xl bg-warning-container p-md text-body-md text-on-warning-container">
                Mode démonstration : les données affichées sont temporaires car l'API n'est pas
                joignable.
              </div>
            )}
          </div>

          {isLoading ? (
            <div className="text-center text-body-md text-on-surface-variant">
              Chargement des forfaits…
            </div>
          ) : (
            <>
              <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-lg">
                {planRows.map((plan, index) => {
                  const isHighlighted = index === highlightedIndex;
                  return (
                    <div
                      className={`rounded-2xl p-lg shadow-md flex flex-col transition-transform hover:-translate-y-1 hover:shadow-xl relative overflow-hidden group ${
                        isHighlighted ? "bg-primary-container" : "bg-surface-container-lowest"
                      }`}
                      key={plan.id}
                    >
                      <div className="flex justify-between items-start mb-md relative z-10">
                        <div>
                          <span
                            className={`inline-block px-sm py-base rounded-full font-caption text-caption font-bold tracking-widest uppercase mb-sm ${
                              isHighlighted
                                ? "bg-secondary text-on-secondary"
                                : "bg-tertiary-fixed text-on-tertiary-fixed-variant"
                            }`}
                          >
                            {isHighlighted ? "Populaire" : "Forfait"}
                          </span>
                          <h3
                            className={`font-headline-lg text-headline-lg ${
                              isHighlighted ? "text-on-primary-container" : "text-on-surface"
                            }`}
                          >
                            {plan.name}
                          </h3>
                        </div>
                        <div className="flex gap-xs">
                          <button
                            aria-label="Modifier le forfait"
                            className={`p-xs transition-colors rounded-full ${
                              isHighlighted
                                ? "text-on-primary-container hover:bg-surface/20"
                                : "text-on-surface-variant hover:text-primary hover:bg-surface-container-high"
                            }`}
                            onClick={() => openPlanForm(plan)}
                            title="Modifier"
                            type="button"
                          >
                            <Pencil className="size-5" />
                          </button>
                          <button
                            aria-label="Supprimer le forfait"
                            className={`p-xs transition-colors rounded-full ${
                              isHighlighted
                                ? "text-on-primary-container hover:text-error-container hover:bg-error/20"
                                : "text-on-surface-variant hover:text-error hover:bg-error-container"
                            }`}
                            onClick={() => handleDelete(plan)}
                            title="Supprimer"
                            type="button"
                          >
                            <Trash2 className="size-5" />
                          </button>
                        </div>
                      </div>
                      <div className="mb-md relative z-10">
                        <div className="flex items-baseline gap-xs">
                          <span
                            className={`font-display-lg text-display-lg ${
                              isHighlighted ? "text-on-primary-container" : "text-primary"
                            }`}
                          >
                            {formatPrice(plan.price)}
                          </span>
                          {plan.price && (
                            <span
                              className={`font-body-md text-body-md ${
                                isHighlighted
                                  ? "text-on-primary-container/80"
                                  : "text-on-surface-variant"
                              }`}
                            >
                              /mois
                            </span>
                          )}
                        </div>
                        <p
                          className={`font-body-md text-body-md mt-xs ${
                            isHighlighted
                              ? "text-on-primary-container/90"
                              : "text-on-surface-variant"
                          }`}
                        >
                          {plan.description || "Forfait personnalisé."}
                        </p>
                      </div>
                      <div
                        className={`h-px w-full mb-md ${
                          isHighlighted ? "bg-on-primary-container/20" : "bg-outline-variant/30"
                        }`}
                      ></div>
                      <div className="space-y-sm mb-lg flex-grow relative z-10">
                        {(plan.options.length > 0
                          ? plan.options.map(optionLabel)
                          : ["Fonctions de base uniquement"]
                        ).map((feature) => (
                          <div className="flex items-center gap-sm" key={feature}>
                            <CircleCheck className="size-5 text-secondary" />
                            <span
                              className={`font-body-md text-body-md ${
                                isHighlighted ? "text-on-primary-container" : "text-on-surface"
                              }`}
                            >
                              {feature}
                            </span>
                          </div>
                        ))}
                      </div>
                      <div
                        className={`py-sm px-md rounded-lg flex items-center justify-between mt-auto ${
                          isHighlighted ? "bg-surface/10 backdrop-blur-sm" : "bg-surface-container"
                        }`}
                      >
                        <span
                          className={`font-label-md text-label-md ${
                            isHighlighted
                              ? "text-on-primary-container/90"
                              : "text-on-surface-variant"
                          }`}
                        >
                          Entreprises actives
                        </span>
                        <span
                          className={`font-headline-md text-headline-md ${
                            isHighlighted ? "text-on-primary-container" : "text-primary"
                          }`}
                        >
                          {plan.activeCompanies ?? "-"}
                        </span>
                      </div>
                    </div>
                  );
                })}
              </div>

              <div className="bg-surface-container-lowest rounded-2xl shadow-sm overflow-hidden mt-xl">
                <div className="p-lg pb-md flex justify-between items-end border-b border-outline-variant/20">
                  <div>
                    <h2 className="font-headline-md text-headline-md text-on-surface">
                      Matrice des Fonctionnalités
                    </h2>
                    <p className="font-body-md text-body-md text-on-surface-variant">
                      Options incluses dans chaque forfait.
                    </p>
                  </div>
                  <button
                    className="flex items-center gap-xs font-label-md text-label-md text-primary hover:text-surface-tint transition-colors"
                    onClick={exportPlansCsv}
                    type="button"
                  >
                    <Download className="size-5" />
                    Exporter CSV
                  </button>
                </div>
                <div className="overflow-x-auto">
                  <table className="w-full text-left border-collapse">
                    <thead>
                      <tr className="bg-surface-container-low">
                        <th className="p-sm font-label-md text-label-md text-on-surface-variant w-1/4">
                          Caractéristique
                        </th>
                        {planRows.map((plan, index) => (
                          <th
                            className={`p-sm font-label-md text-label-md text-on-surface w-1/4 ${
                              index === highlightedIndex ? "bg-primary-fixed/20" : ""
                            }`}
                            key={plan.id}
                          >
                            {plan.name}
                            {index === highlightedIndex && (
                              <Star className="inline-block size-4 align-text-bottom ml-1 text-primary" />
                            )}
                          </th>
                        ))}
                      </tr>
                    </thead>
                    <tbody className="font-body-md text-body-md text-on-surface divide-y divide-outline-variant/10">
                      {(
                        [
                          [
                            "Prix de base",
                            (plan: UiPlan) =>
                              plan.price ? `${formatPrice(plan.price)} / mois` : "Sur devis",
                          ],
                          ...OPTION_SLUGS.map(
                            (slug) =>
                              [
                                optionLabel(slug),
                                (plan: UiPlan) => (plan.options.includes(slug) ? "Inclus" : "—"),
                              ] as [string, (plan: UiPlan) => string],
                          ),
                        ] satisfies Array<[string, (plan: UiPlan) => string]>
                      ).map(([label, formatter]) => (
                        <tr
                          className="hover:bg-tertiary-fixed/30 transition-colors"
                          key={String(label)}
                        >
                          <td className="p-sm font-medium">{label}</td>
                          {planRows.map((plan, index) => (
                            <td
                              className={`p-sm ${index === highlightedIndex ? "bg-primary-fixed/10 font-medium text-primary" : ""}`}
                              key={plan.id}
                            >
                              {formatter(plan)}
                            </td>
                          ))}
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              </div>
            </>
          )}
        </div>
      </div>

      {isFormOpen && (
        <div className="fixed inset-0 z-[60] flex items-center justify-center bg-on-surface/40 px-md py-lg">
          <form
            className="max-h-full w-full max-w-2xl overflow-y-auto rounded-2xl bg-surface p-lg shadow-2xl"
            onSubmit={submitPlan}
          >
            <div className="mb-lg flex items-start justify-between gap-md">
              <div>
                <h2 className="font-headline-lg text-headline-lg text-on-surface">
                  {editingId ? "Modifier un forfait" : "Créer un forfait"}
                </h2>
                <p className="font-body-md text-body-md text-on-surface-variant">
                  Définissez le nom, le prix mensuel et la description de l'offre.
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
              {(
                [
                  ["name", "Nom du forfait", "text"],
                  ["price", "Prix mensuel (€) — vide ou 0 = sur devis", "number"],
                ] as const
              ).map(([field, label, type]) => (
                <label className="flex flex-col gap-xs" key={field}>
                  <span className="font-label-md text-label-md text-on-surface">{label}</span>
                  <input
                    className="rounded-lg border border-outline-variant bg-surface-container-low px-sm py-sm text-body-md text-on-surface outline-none focus:border-primary focus:ring-2 focus:ring-primary/20"
                    min={type === "number" ? "0" : undefined}
                    placeholder={field === "name" ? "ex. Business Premium" : "ex. 99"}
                    required={field === "name"}
                    step={type === "number" ? "0.01" : undefined}
                    type={type}
                    value={form[field]}
                    onChange={(event) => setForm({ ...form, [field]: event.target.value })}
                  />
                </label>
              ))}
              <label className="flex flex-col gap-xs md:col-span-2">
                <span className="font-label-md text-label-md text-on-surface">Description</span>
                <textarea
                  className="min-h-24 rounded-lg border border-outline-variant bg-surface-container-low px-sm py-sm text-body-md text-on-surface outline-none focus:border-primary focus:ring-2 focus:ring-primary/20"
                  placeholder="Décrivez à qui s'adresse ce forfait..."
                  value={form.description}
                  onChange={(event) => setForm({ ...form, description: event.target.value })}
                />
              </label>
            </div>
            <div className="mt-lg flex justify-end gap-sm">
              <button
                className="rounded-full px-md py-sm font-label-md text-label-md text-on-surface hover:bg-surface-container-high"
                onClick={() => setIsFormOpen(false)}
                type="button"
              >
                Annuler
              </button>
              <button
                className="rounded-full bg-primary px-lg py-sm font-label-md text-label-md text-on-primary hover:bg-primary-container"
                type="submit"
              >
                {editingId ? "Enregistrer les modifications" : "Créer le forfait"}
              </button>
            </div>
          </form>
        </div>
      )}
    </AdminLayout>
  );
}

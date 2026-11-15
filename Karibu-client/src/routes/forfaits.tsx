import { createFileRoute } from "@tanstack/react-router";
import { useEffect, useMemo, useState, type FormEvent } from "react";
import { CircleCheck, Download, Pencil, Star, Trash2, X } from "lucide-react";
import { AdminLayout } from "@/components/AdminLayout";
import { useSafePlans } from "@/api/hooks/safe-hooks";
import { useCreatePlan, useUpdatePlan, useDeletePlan } from "@/api/hooks/mutations";
import type { Plan as ApiPlan, PlanCreateRequest } from "@/api/types";

type UiPlan = {
  id: string;
  name: string;
  price: string;
  adminLimit: string;
  employeeLimit: string;
  beneficiaryLimit: string;
  description: string;
  features: string[];
  activeCompanies?: number | undefined;
};

type PlanForm = {
  name: string;
  price: string;
  adminLimit: string;
  employeeLimit: string;
  beneficiaryLimit: string;
  description: string;
};

const EMPTY_PLAN: PlanForm = {
  name: "",
  price: "",
  adminLimit: "",
  employeeLimit: "",
  beneficiaryLimit: "",
  description: "",
};

function parseLimit(features: string[] | undefined, keywords: string[]): string {
  if (!features) return "";
  for (const feature of features) {
    const lower = feature.toLowerCase();
    for (const keyword of keywords) {
      if (lower.includes(keyword)) {
        const match = feature.match(/(\d+)/);
        if (match) return match[1] ?? "";
      }
    }
  }
  return "";
}

function toUiPlan(apiPlan: ApiPlan): UiPlan {
  const raw = apiPlan as ApiPlan & Record<string, unknown>;
  const features = Array.isArray(raw.features) ? raw.features.map((f) => String(f)) : [];
  const price = typeof raw.price === "number" ? String(raw.price) : "";

  return {
    id: raw.id,
    name: raw.name,
    price,
    adminLimit: parseLimit(features, ["admin", "administrator"]),
    employeeLimit: parseLimit(features, ["employee", "user", "member"]),
    beneficiaryLimit: parseLimit(features, ["beneficiary", "patient"]),
    description: features.join(". "),
    features,
    activeCompanies:
      typeof raw["active_companies"] === "number"
        ? raw["active_companies"]
        : typeof raw["activeCompanies"] === "number"
          ? raw["activeCompanies"]
          : undefined,
  };
}

function toApiPlan(form: PlanForm): PlanCreateRequest {
  const features: string[] = [];
  if (form.employeeLimit) features.push(`Up to ${form.employeeLimit} employees`);
  if (form.adminLimit) features.push(`Up to ${form.adminLimit} administrators`);
  if (form.beneficiaryLimit) features.push(`Up to ${form.beneficiaryLimit} beneficiaries`);
  if (form.description) features.push(form.description);

  return {
    name: form.name,
    ...(form.price ? { price: Number(form.price) } : {}),
    features,
  };
}

function formatPrice(value: string): string {
  if (!value) return "Sur devis";
  return `${value}€`;
}

function formatLimit(value: string | undefined): string {
  if (!value) return "Illimités";
  return value;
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
  const createMutation = useCreatePlan();
  const updateMutation = useUpdatePlan();
  const deleteMutation = useDeletePlan();

  const [isFormOpen, setIsFormOpen] = useState(false);
  const [editingId, setEditingId] = useState<string | null>(null);
  const [form, setForm] = useState<PlanForm>(EMPTY_PLAN);
  const [notice, setNotice] = useState("");

  const plans = useMemo<UiPlan[]>(() => (data?.data ?? []).map(toUiPlan), [data]);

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
            adminLimit: plan.adminLimit,
            employeeLimit: plan.employeeLimit,
            beneficiaryLimit: plan.beneficiaryLimit,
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
        await updateMutation.execute(editingId, toApiPlan(form));
        setNotice(`Le forfait ${form.name} a été modifié avec succès.`);
      } else {
        await createMutation.execute(toApiPlan(form));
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
      ["Forfait", "Prix mensuel", "Employés", "Administrateurs", "Bénéficiaires"],
      ...plans.map((plan) => [
        plan.name,
        `${plan.price || "Sur devis"}`,
        plan.employeeLimit || "Illimités",
        plan.adminLimit || "Illimités",
        plan.beneficiaryLimit || "Illimités",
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
  const highlightedIndex = planRows.findIndex((p) => p.name.toLowerCase().includes("premium"));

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
                Configurez les offres d'abonnement, définissez les plafonds d'utilisateurs et
                ajustez les tarifications pour les structures partenaires.
              </p>
            </div>
            <div className="col-span-12 md:col-span-5 lg:col-span-4 flex flex-col gap-sm justify-end">
              <div className="bg-surface-container-low rounded-xl p-sm shadow-sm flex items-center justify-between">
                <div>
                  <span className="block font-caption text-caption text-outline uppercase tracking-wider mb-base">
                    Revenu Mensuel Récurrent
                  </span>
                  <span className="font-headline-lg text-headline-lg text-on-surface">-</span>
                </div>
              </div>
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
                        {[
                          `Jusqu'à ${formatLimit(plan.employeeLimit)} employés`,
                          `Jusqu'à ${formatLimit(plan.adminLimit)} administrateurs`,
                          `${formatLimit(plan.beneficiaryLimit)} bénéficiaires max`,
                        ].map((feature) => (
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
                      Vue détaillée des allocations par forfait.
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
                          ["Prix de base", (plan: UiPlan) => `${plan.price || "Sur mesure"} € / m`],
                          ["Limite Employés", (plan: UiPlan) => formatLimit(plan.employeeLimit)],
                          [
                            "Limite Administrateurs",
                            (plan: UiPlan) => formatLimit(plan.adminLimit),
                          ],
                          [
                            "Limite Bénéficiaires",
                            (plan: UiPlan) => formatLimit(plan.beneficiaryLimit),
                          ],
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
                  Définissez le prix et les limites incluses dans l'offre.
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
                  ["price", "Prix mensuel (€)", "number"],
                  ["adminLimit", "Nombre d'administrateurs", "number"],
                  ["employeeLimit", "Limite d'employés", "number"],
                  ["beneficiaryLimit", "Limite de bénéficiaires", "number"],
                ] as const
              ).map(([field, label, type]) => (
                <label className="flex flex-col gap-xs" key={field}>
                  <span className="font-label-md text-label-md text-on-surface">{label}</span>
                  <input
                    className="rounded-lg border border-outline-variant bg-surface-container-low px-sm py-sm text-body-md text-on-surface outline-none focus:border-primary focus:ring-2 focus:ring-primary/20"
                    min={type === "number" ? "0" : undefined}
                    placeholder={
                      field === "name"
                        ? "ex. Business Premium"
                        : field === "price"
                          ? "ex. 399"
                          : field === "adminLimit"
                            ? "ex. 5 (vide = illimité)"
                            : field === "employeeLimit"
                              ? "ex. 50"
                              : "ex. 200"
                    }
                    required={field === "name"}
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
                  placeholder="Décrivez les services et limites inclus dans ce forfait..."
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

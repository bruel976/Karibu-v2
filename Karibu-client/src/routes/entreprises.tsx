import { createFileRoute } from "@tanstack/react-router";
import { useEffect, useMemo, useState, type FormEvent } from "react";
import { AdminLayout } from "@/components/AdminLayout";
import { useSafeAdminTenants, useSafePlans } from "@/api/hooks/safe-hooks";
import { useCreateTenant, useUpdateTenant } from "@/api/hooks/mutations";
import { useChangeTenantPlan, useRenewTenantSubscription } from "@/api/hooks/mutations";
import { useKaribuApi } from "@/api/react-provider";
import type { Tenant as ApiTenant, TenantCreateRequest } from "@/api/types";
import {
  Building,
  Building2,
  CirclePause,
  CirclePlay,
  CreditCard,
  Download,
  MoreVertical,
  Pencil,
  Search,
  Trash2,
  TrendingUp,
  X,
} from "lucide-react";

type CompanyStatus = "Actif" | "Inactif";

type Company = {
  id: string;
  name: string;
  sector: string;
  email: string;
  phone: string;
  plan: string;
  status: CompanyStatus;
  employees?: number | undefined;
  renewal?: string | undefined;
  planId?: string | undefined;
  code?: string | undefined;
  siret?: string | undefined;
  adresse?: string | undefined;
  expiresOn?: string | undefined;
  logicielCible?: TenantForm["logicielCible"] | undefined;
  modeGestion?: TenantForm["modeGestion"] | undefined;
  nuitDebut?: string | undefined;
  nuitFin?: string | undefined;
  contactPrenom?: string | undefined;
  contactNom?: string | undefined;
};

type PayrollDossier = { numero: string; etablissements: string[] };
type TenantForm = {
  nom: string;
  code: string;
  siret: string;
  adresse: string;
  contactPrenom: string;
  contactNom: string;
  contactEmail: string;
  contactTelephone: string;
  forfait: string;
  expiresOn: string;
  status: "active" | "inactive";
  logicielCible: "silae" | "sage100" | "sage_bc" | "payfit" | "generique";
  modeGestion: "" | "interne" | "expert_comptable";
  nuitDebut: string;
  nuitFin: string;
  dossiers: PayrollDossier[];
};

const EMPTY_COMPANY: TenantForm = {
  nom: "",
  code: "",
  siret: "",
  adresse: "",
  contactPrenom: "",
  contactNom: "",
  contactEmail: "",
  contactTelephone: "",
  forfait: "",
  expiresOn: "",
  status: "active",
  logicielCible: "generique",
  modeGestion: "",
  nuitDebut: "21:00",
  nuitFin: "06:00",
  dossiers: [],
};

const statusLabels = {
  active: "Actif",
  inactive: "Inactif",
} as const;

const SOFTWARE_LABELS: Record<string, TenantForm["logicielCible"]> = {
  generic: "generique",
  generique: "generique",
  silae: "silae",
  sage100: "sage100",
  sage_bc: "sage_bc",
  payfit: "payfit",
};

function toTimeInput(rawValue: unknown): string | undefined {
  return typeof rawValue === "string" && rawValue.length >= 5 ? rawValue.slice(0, 5) : undefined;
}

function toUiCompany(apiTenant: ApiTenant): Company {
  const raw = apiTenant as ApiTenant & Record<string, unknown>;
  const rawStatus = String(raw["status"] ?? "active").toLowerCase();
  const status: CompanyStatus =
    rawStatus === "inactive" || rawStatus === "suspended" ? "Inactif" : "Actif";

  const expiresRaw =
    typeof raw["expires_on"] === "string"
      ? raw["expires_on"]
      : typeof raw["renewal"] === "string"
        ? raw["renewal"]
        : undefined;
  const expiresOn = expiresRaw ? expiresRaw.slice(0, 10) : undefined;
  const renewal = expiresRaw
    ? new Date(expiresRaw).toLocaleDateString("fr-FR", {
        day: "2-digit",
        month: "short",
        year: "numeric",
      })
    : undefined;

  const planValue = raw["plan"];
  const planName =
    typeof planValue === "string"
      ? planValue
      : planValue && typeof planValue === "object"
        ? String((planValue as Record<string, unknown>)["name"] ?? "")
        : typeof raw["plan_name"] === "string"
          ? raw["plan_name"]
          : "-";

  // Le détail tenant (GET /admin/tenants/{id}) charge la relation contactUser,
  // sérialisée sous la clé snake_case "contact_user" par Laravel.
  const contactValue = raw["contact_user"] ?? raw["contact"] ?? raw["referent"];
  const contact =
    contactValue && typeof contactValue === "object"
      ? (contactValue as Record<string, unknown>)
      : undefined;
  const referentFirstName =
    typeof raw["referent_first_name"] === "string"
      ? raw["referent_first_name"]
      : typeof contact?.["first_name"] === "string"
        ? contact["first_name"]
        : undefined;
  const referentLastName =
    typeof raw["referent_last_name"] === "string"
      ? raw["referent_last_name"]
      : typeof contact?.["last_name"] === "string"
        ? contact["last_name"]
        : undefined;
  const referentEmail =
    typeof raw["referent_email"] === "string"
      ? raw["referent_email"]
      : typeof contact?.["email"] === "string"
        ? contact["email"]
        : undefined;
  const referentPhone =
    typeof raw["referent_phone"] === "string"
      ? raw["referent_phone"]
      : typeof contact?.["phone"] === "string"
        ? contact["phone"]
        : undefined;

  const managementMode = raw["payroll_management_mode"];
  const targetSoftware = raw["payroll_target_software"];

  return {
    id: raw.id,
    name: raw.name,
    sector: typeof raw["sector"] === "string" ? raw["sector"] : "-",
    email: typeof raw["email"] === "string" ? raw["email"] : (referentEmail ?? ""),
    phone: typeof raw["phone"] === "string" ? raw["phone"] : (referentPhone ?? ""),
    plan: planName || "-",
    status,
    employees: typeof raw["employees"] === "number" ? raw["employees"] : undefined,
    renewal,
    planId: typeof raw["plan_id"] === "string" ? raw["plan_id"] : undefined,
    code: typeof raw["code"] === "string" ? raw["code"] : undefined,
    siret: typeof raw["siret"] === "string" ? raw["siret"] : undefined,
    adresse: typeof raw["address"] === "string" ? raw["address"] : undefined,
    expiresOn,
    logicielCible:
      typeof targetSoftware === "string"
        ? (SOFTWARE_LABELS[targetSoftware] ?? "generique")
        : "generique",
    modeGestion:
      managementMode === "interne" || managementMode === "expert_comptable" ? managementMode : "",
    nuitDebut: toTimeInput(raw["payroll_night_start"]) ?? "21:00",
    nuitFin: toTimeInput(raw["payroll_night_end"]) ?? "06:00",
    contactPrenom: referentFirstName,
    contactNom: referentLastName,
  };
}

function companyToForm(company: Company): TenantForm {
  return {
    ...EMPTY_COMPANY,
    nom: company.name,
    code: company.code ?? "",
    siret: company.siret ?? "",
    adresse: company.adresse ?? "",
    contactPrenom: company.contactPrenom ?? "",
    contactNom: company.contactNom ?? "",
    contactEmail: company.email,
    contactTelephone: company.phone,
    forfait: company.planId ?? "",
    expiresOn: company.expiresOn ?? "",
    status: company.status === "Actif" ? "active" : "inactive",
    logicielCible: company.logicielCible ?? "generique",
    modeGestion: company.modeGestion ?? "",
    nuitDebut: company.nuitDebut ?? "21:00",
    nuitFin: company.nuitFin ?? "06:00",
  };
}

function toApiTenant(form: TenantForm, options?: { omitReferent?: boolean }): TenantCreateRequest {
  return {
    name: form.nom,
    code: form.code || undefined,
    status: form.status === "inactive" ? "suspended" : "active",
    plan_id: form.forfait || undefined,
    expires_on: form.expiresOn || undefined,
    address: form.adresse || undefined,
    siret: form.siret || undefined,
    payroll_target_software: form.logicielCible === "generique" ? "generic" : form.logicielCible,
    payroll_management_mode: form.modeGestion || undefined,
    payroll_night_start: form.nuitDebut ? `${form.nuitDebut}:00` : undefined,
    payroll_night_end: form.nuitFin ? `${form.nuitFin}:00` : undefined,
    // Référent : provoque la création automatique de son compte tenant_admin
    // côté API, sans mot de passe (première connexion par code à usage unique).
    // En modification, on ne renvoie ces champs que s'ils ont changé, pour
    // éviter de déclencher un nouvel envoi d'invitation à chaque sauvegarde.
    referent_first_name: options?.omitReferent ? undefined : form.contactPrenom || undefined,
    referent_last_name: options?.omitReferent ? undefined : form.contactNom || undefined,
    referent_email: options?.omitReferent ? undefined : form.contactEmail || undefined,
    referent_phone: options?.omitReferent ? undefined : form.contactTelephone || undefined,
  };
}

function defaultExpiryDate(): string {
  return new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString().slice(0, 10);
}

export const Route = createFileRoute("/entreprises")({
  component: Entreprises,
  head: () => ({
    meta: [
      { title: "Entreprises — Karibu Dagoni" },
      {
        name: "description",
        content:
          "Gestion centralisée des entreprises locataires, abonnements et chiffre d'affaires.",
      },
      { property: "og:title", content: "Entreprises — Karibu Dagoni" },
      {
        property: "og:description",
        content:
          "Gestion centralisée des entreprises locataires, abonnements et chiffre d'affaires.",
      },
      { property: "og:url", content: "/entreprises" },
    ],
    links: [{ rel: "canonical", href: "/entreprises" }],
  }),
});

function Entreprises() {
  const {
    data,
    status,
    isUsingFallback,
    execute: refetch,
  } = useSafeAdminTenants({
    page: 1,
    per_page: 50,
  });
  const createMutation = useCreateTenant();
  const updateMutation = useUpdateTenant();
  const changePlanMutation = useChangeTenantPlan();
  const renewMutation = useRenewTenantSubscription();
  const karibuApi = useKaribuApi();
  const { data: plansData } = useSafePlans({ page: 1, per_page: 100 });

  const [isFormOpen, setIsFormOpen] = useState(false);
  const [editingCompany, setEditingCompany] = useState<Company | null>(null);
  const [form, setForm] = useState<TenantForm>(EMPTY_COMPANY);
  const [notice, setNotice] = useState("");
  const [query, setQuery] = useState("");
  const [statusFilter, setStatusFilter] = useState<"" | CompanyStatus>("");

  const availablePlans = useMemo(
    () =>
      (plansData?.data ?? []).filter(
        (plan) => (plan as Record<string, unknown>)["is_active"] !== false,
      ),
    [plansData],
  );

  const planNames = useMemo(
    () => new Map(availablePlans.map((plan) => [plan.id, plan.name])),
    [availablePlans],
  );

  const companies = useMemo<Company[]>(
    () =>
      (data?.data ?? []).map((tenant) => {
        const company = toUiCompany(tenant);
        if (company.planId && planNames.has(company.planId)) {
          company.plan = planNames.get(company.planId) ?? company.plan;
        }
        return company;
      }),
    [data, planNames],
  );

  useEffect(() => {
    if (!notice) return;
    const timer = setTimeout(() => setNotice(""), 5000);
    return () => clearTimeout(timer);
  }, [notice]);

  const filteredCompanies = useMemo(
    () =>
      companies.filter((company) => {
        const matchesQuery = company.name.toLowerCase().includes(query.toLowerCase());
        return matchesQuery && (!statusFilter || company.status === statusFilter);
      }),
    [companies, query, statusFilter],
  );

  const openCreateForm = () => {
    setEditingCompany(null);
    setForm({ ...EMPTY_COMPANY, expiresOn: defaultExpiryDate() });
    setIsFormOpen(true);
  };

  const openEditForm = async (company: Company) => {
    setEditingCompany(company);
    setForm(companyToForm(company));
    setIsFormOpen(true);
    try {
      // La liste ne contient pas tout (référent, etc.) : on charge le détail.
      const detail = await karibuApi.admin.getTenant(company.id);
      const detailCompany = toUiCompany(detail);
      const enriched: Company = {
        ...company,
        ...(Object.fromEntries(
          Object.entries(detailCompany).filter(([, value]) => value !== undefined),
        ) as Partial<Company>),
      };
      if (!enriched.plan || enriched.plan === "-") enriched.plan = company.plan;
      if (!enriched.planId) enriched.planId = company.planId;
      setEditingCompany(enriched);
      setForm((current) => ({ ...current, ...companyToForm(enriched) }));
    } catch {
      // API indisponible : on conserve les données de la liste.
    }
  };

  const submitCompany = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    try {
      if (editingCompany) {
        const referentUnchanged =
          form.contactPrenom === (editingCompany.contactPrenom ?? "") &&
          form.contactNom === (editingCompany.contactNom ?? "") &&
          form.contactEmail === (editingCompany.email ?? "") &&
          form.contactTelephone === (editingCompany.phone ?? "");
        await updateMutation.execute(
          editingCompany.id,
          toApiTenant(form, { omitReferent: referentUnchanged }),
        );
        setNotice(`${form.nom} a été modifiée avec succès.`);
      } else {
        await createMutation.execute(toApiTenant(form));
        setNotice(`${form.nom} a été ajoutée aux entreprises.`);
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

  const handleChangePlan = async () => {
    if (!editingCompany) return;
    if (!form.forfait) {
      setNotice("Sélectionnez un forfait avant de valider le changement.");
      return;
    }
    try {
      await changePlanMutation.execute(editingCompany.id, form.forfait);
      setNotice(`Le forfait de ${form.nom} a été remplacé.`);
      void refetch();
    } catch (error) {
      setNotice(
        error instanceof Error
          ? error.message
          : "Une erreur est survenue lors du changement de forfait.",
      );
    }
  };

  const handleRenew = async () => {
    if (!editingCompany) return;
    try {
      await renewMutation.execute(editingCompany.id, 30);
      setNotice(`L'abonnement de ${form.nom} a été renouvelé de 30 jours.`);
      void refetch();
    } catch (error) {
      setNotice(
        error instanceof Error ? error.message : "Une erreur est survenue lors du renouvellement.",
      );
    }
  };

  const toggleCompanyStatus = async () => {
    if (!editingCompany) return;
    const nextStatus = form.status === "inactive" ? "active" : "suspended";
    try {
      await updateMutation.execute(editingCompany.id, { status: nextStatus });
      setNotice(
        nextStatus === "suspended"
          ? `${form.nom} a été suspendue.`
          : `${form.nom} a été réactivée.`,
      );
      setIsFormOpen(false);
      void refetch();
    } catch (error) {
      setNotice(
        error instanceof Error
          ? error.message
          : "Une erreur est survenue lors du changement de statut.",
      );
    }
  };

  const toggleCompanyStatusById = async (company: Company) => {
    const nextStatus = company.status === "Actif" ? "suspended" : "active";
    try {
      await updateMutation.execute(company.id, { status: nextStatus });
      setNotice(
        nextStatus === "suspended"
          ? `${company.name} a été suspendue.`
          : `${company.name} a été réactivée.`,
      );
      void refetch();
    } catch (error) {
      setNotice(
        error instanceof Error
          ? error.message
          : "Une erreur est survenue lors du changement de statut.",
      );
    }
  };

  const exportCompaniesCsv = () => {
    const csv = [
      ["Entreprise", "Secteur", "Forfait", "Statut", "Renouvellement"],
      ...filteredCompanies.map((company) => [
        company.name,
        company.sector,
        company.plan,
        company.status,
        company.renewal ?? "N/A",
      ]),
    ]
      .map((row) => row.map((value) => `"${String(value).replaceAll('"', '""')}"`).join(","))
      .join("\n");
    const url = URL.createObjectURL(new Blob([csv], { type: "text/csv;charset=utf-8" }));
    const link = document.createElement("a");
    link.href = url;
    link.download = "entreprises.csv";
    link.click();
    URL.revokeObjectURL(url);
  };

  const isLoading =
    status === "pending" ||
    createMutation.status === "pending" ||
    updateMutation.status === "pending";

  return (
    <AdminLayout allowedRoles={["super_admin"]}>
      <div className="flex flex-col w-full">
        <div className="px-xl py-lg flex flex-col gap-lg">
          <div className="flex justify-between items-end mb-sm">
            <div className="flex flex-col gap-xs">
              <h1 className="font-display-lg text-display-lg text-on-background m-0 p-0 leading-none">
                Entreprises
              </h1>
              <p className="font-body-lg text-body-lg text-on-surface-variant m-0 p-0 max-w-2xl">
                Gestion centralisée des locataires (Tenants). Supervisez les abonnements, le chiffre
                d'affaires et l'activité de vos clients.
              </p>
            </div>
            <button
              className="bg-primary text-on-primary hover:bg-primary-container hover:text-on-primary-container px-md py-sm rounded-full font-label-md text-label-md flex items-center gap-xs transition-colors shadow-sm hover:shadow-md h-fit"
              onClick={openCreateForm}
              type="button"
            >
              <Building2 className="size-5" />
              Ajouter une entreprise
            </button>
          </div>

          {isUsingFallback && (
            <div className="rounded-xl bg-warning-container p-md text-body-md text-on-warning-container">
              Mode démonstration : les données affichées sont temporaires car l'API n'est pas
              joignable.
            </div>
          )}

          {notice && (
            <div className="flex items-center justify-between rounded-lg bg-secondary-fixed/30 px-md py-sm text-body-md text-on-surface">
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

          <div className="grid grid-cols-1 md:grid-cols-3 gap-md mb-md">
            <div className="bg-surface-container-lowest rounded-xl p-md shadow-[0_4px_20px_rgba(0,0,0,0.03)] flex flex-col gap-sm relative overflow-hidden group hover:shadow-[0_8px_30px_rgba(0,0,0,0.06)] transition-shadow">
              <div className="absolute -right-6 -top-6 w-24 h-24 bg-primary-fixed/20 rounded-full blur-2xl group-hover:bg-primary-fixed/40 transition-colors"></div>
              <div className="flex justify-between items-start z-10">
                <span className="font-label-md text-label-md text-on-surface-variant uppercase tracking-wider">
                  Total Tenants
                </span>
                <div className="bg-surface-container-high w-8 h-8 rounded-full flex items-center justify-center text-primary">
                  <Building className="size-[18px]" />
                </div>
              </div>
              <div className="flex items-baseline gap-sm z-10 mt-sm">
                <span className="font-display-lg text-display-lg text-on-surface">
                  {companies.length}
                </span>
              </div>
            </div>
            <div className="bg-surface-container-lowest rounded-xl p-md shadow-[0_4px_20px_rgba(0,0,0,0.03)] flex flex-col gap-sm relative overflow-hidden group hover:shadow-[0_8px_30px_rgba(0,0,0,0.06)] transition-shadow">
              <div className="absolute -right-6 -top-6 w-24 h-24 bg-secondary-fixed/20 rounded-full blur-2xl group-hover:bg-secondary-fixed/40 transition-colors"></div>
              <div className="flex justify-between items-start z-10">
                <span className="font-label-md text-label-md text-on-surface-variant uppercase tracking-wider">
                  Actives
                </span>
                <div className="bg-surface-container-high w-8 h-8 rounded-full flex items-center justify-center text-secondary">
                  <CreditCard className="size-[18px]" />
                </div>
              </div>
              <div className="flex items-baseline gap-sm z-10 mt-sm">
                <span className="font-display-lg text-display-lg text-on-surface">
                  {companies.filter((c) => c.status === "Actif").length}
                </span>
              </div>
            </div>
            <div className="bg-surface-container-lowest rounded-xl p-md shadow-[0_4px_20px_rgba(0,0,0,0.03)] flex flex-col gap-sm relative overflow-hidden group hover:shadow-[0_8px_30px_rgba(0,0,0,0.06)] transition-shadow">
              <div className="absolute -right-6 -top-6 w-24 h-24 bg-error-container/20 rounded-full blur-2xl group-hover:bg-error-container/40 transition-colors"></div>
              <div className="flex justify-between items-start z-10">
                <span className="font-label-md text-label-md text-on-surface-variant uppercase tracking-wider">
                  Inactives
                </span>
                <div className="bg-surface-container-high w-8 h-8 rounded-full flex items-center justify-center text-tertiary">
                  <TrendingUp className="size-[18px]" />
                </div>
              </div>
              <div className="flex items-baseline gap-sm z-10 mt-sm">
                <span className="font-display-lg text-display-lg text-on-surface">
                  {companies.filter((c) => c.status === "Inactif").length}
                </span>
              </div>
            </div>
          </div>

          <div className="bg-surface-container-lowest rounded-xl shadow-[0_4px_20px_rgba(0,0,0,0.02)] flex flex-col">
            <div className="p-md flex flex-col md:flex-row justify-between items-center gap-md border-b border-surface-container-highest">
              <div className="relative w-full md:w-96 group">
                <Search className="absolute left-3 top-1/2 -translate-y-1/2 text-on-surface-variant group-focus-within:text-primary transition-colors size-5" />
                <input
                  aria-label="Rechercher une entreprise"
                  className="w-full bg-surface-container-low text-on-surface font-body-md text-body-md pl-10 pr-sm py-sm rounded-lg focus:outline-none focus:ring-2 focus:ring-primary/20 transition-all border border-transparent focus:border-primary/50"
                  placeholder="Rechercher une entreprise..."
                  value={query}
                  onChange={(event) => setQuery(event.target.value)}
                  type="text"
                />
              </div>
              <div className="flex gap-sm w-full md:w-auto">
                <select
                  aria-label="Filtrer les entreprises par statut"
                  className="bg-surface-container-high text-on-surface px-sm py-xs rounded-lg font-label-md text-label-md outline-none"
                  value={statusFilter}
                  onChange={(event) => setStatusFilter(event.target.value as "" | CompanyStatus)}
                >
                  <option value="">Tous les statuts</option>
                  <option value="Actif">Actives</option>
                  <option value="Inactif">Inactives</option>
                </select>
                <button
                  className="bg-surface-container-high text-on-surface hover:bg-surface-variant px-sm py-xs rounded-lg font-label-md text-label-md flex items-center gap-xs transition-colors flex-1 md:flex-none justify-center"
                  onClick={exportCompaniesCsv}
                  type="button"
                >
                  <Download className="size-[18px]" /> Exporter
                </button>
              </div>
            </div>
            <div className="overflow-x-auto">
              {isLoading ? (
                <div className="p-xl text-center text-body-md text-on-surface-variant">
                  Chargement des entreprises…
                </div>
              ) : filteredCompanies.length === 0 ? (
                <div className="p-xl text-center text-body-md text-on-surface-variant">
                  Aucune entreprise.
                </div>
              ) : (
                <table className="w-full text-left border-collapse">
                  <thead>
                    <tr className="bg-surface-container/50">
                      <th className="px-md py-sm font-label-md text-label-md text-on-surface-variant w-1/4">
                        Entreprise
                      </th>
                      <th className="px-md py-sm font-label-md text-label-md text-on-surface-variant">
                        Statut
                      </th>
                      <th className="px-md py-sm font-label-md text-label-md text-on-surface-variant">
                        Employés
                      </th>
                      <th className="px-md py-sm font-label-md text-label-md text-on-surface-variant">
                        Forfait
                      </th>
                      <th className="px-md py-sm font-label-md text-label-md text-on-surface-variant text-right">
                        Renouvellement
                      </th>
                      <th className="px-md py-sm font-label-md text-label-md text-on-surface-variant w-16"></th>
                    </tr>
                  </thead>
                  <tbody className="font-body-md text-body-md">
                    {filteredCompanies.map((company) => (
                      <tr
                        className={`border-b border-surface-container-highest hover:bg-tertiary-fixed/20 transition-colors group ${
                          company.status === "Inactif" ? "bg-error-container/10" : ""
                        }`}
                        key={company.id}
                      >
                        <td className="px-md py-sm">
                          <div className="flex items-center gap-sm">
                            <div className="w-10 h-10 rounded bg-primary-container text-on-primary-container flex items-center justify-center font-headline-md text-headline-md shrink-0">
                              {company.name.charAt(0).toUpperCase()}
                            </div>
                            <div className="min-w-0">
                              <p className="font-headline-md text-body-md text-on-surface truncate m-0">
                                {company.name}
                              </p>
                              <p className="font-caption text-caption text-on-surface-variant truncate m-0">
                                {company.sector}
                              </p>
                            </div>
                          </div>
                        </td>
                        <td className="px-md py-sm">
                          <span
                            className={`inline-flex items-center gap-1 px-2 py-1 rounded-full font-caption text-caption ${
                              company.status === "Actif"
                                ? "bg-secondary-fixed text-on-secondary-fixed"
                                : company.status === "Inactif"
                                  ? "bg-error-container text-on-error-container"
                                  : "bg-surface-variant text-on-surface-variant"
                            }`}
                          >
                            <span
                              className={`w-1.5 h-1.5 rounded-full ${
                                company.status === "Actif"
                                  ? "bg-secondary"
                                  : company.status === "Inactif"
                                    ? "bg-error"
                                    : "bg-outline"
                              }`}
                            ></span>
                            {company.status}
                          </span>
                        </td>
                        <td className="px-md py-sm text-on-surface font-variant-numeric tabular-nums">
                          {company.employees ?? "-"}
                        </td>
                        <td className="px-md py-sm text-on-surface">{company.plan}</td>
                        <td className="px-md py-sm text-right text-on-surface-variant font-variant-numeric tabular-nums">
                          {company.renewal ?? "N/A"}
                        </td>
                        <td className="px-md py-sm text-right">
                          <div className="flex items-center justify-end gap-xs">
                            <button
                              aria-label={
                                company.status === "Actif"
                                  ? `Suspendre ${company.name}`
                                  : `Réactiver ${company.name}`
                              }
                              className={`transition-colors opacity-0 group-hover:opacity-100 p-1 rounded ${
                                company.status === "Actif"
                                  ? "text-on-surface-variant hover:text-error hover:bg-error-container"
                                  : "text-on-surface-variant hover:text-secondary hover:bg-secondary-fixed/40"
                              }`}
                              disabled={updateMutation.status === "pending"}
                              onClick={() => void toggleCompanyStatusById(company)}
                              title={company.status === "Actif" ? "Suspendre" : "Réactiver"}
                              type="button"
                            >
                              {company.status === "Actif" ? (
                                <CirclePause className="size-5" />
                              ) : (
                                <CirclePlay className="size-5" />
                              )}
                            </button>
                            <button
                              aria-label="Modifier l'entreprise"
                              className="text-on-surface-variant hover:text-primary transition-colors opacity-0 group-hover:opacity-100 p-1 rounded hover:bg-surface-container"
                              onClick={() => openEditForm(company)}
                              title="Modifier l'entreprise"
                              type="button"
                            >
                              <Pencil className="size-5" />
                            </button>
                          </div>
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              )}
            </div>
            <div className="p-md flex items-center justify-between border-t border-surface-container-highest">
              <p className="font-caption text-caption text-on-surface-variant m-0">
                Affichage de {filteredCompanies.length} sur {companies.length} entreprises
              </p>
            </div>
          </div>
        </div>
      </div>

      {isFormOpen && (
        <div className="fixed inset-0 z-[60] flex items-center justify-center bg-on-surface/40 px-md py-lg">
          <form
            className="max-h-full w-full max-w-2xl overflow-y-auto rounded-2xl bg-surface p-lg shadow-2xl"
            onSubmit={submitCompany}
          >
            <div className="mb-lg flex items-start justify-between gap-md">
              <div>
                <h2 className="font-headline-lg text-headline-lg text-on-surface">
                  {editingCompany ? "Modifier une entreprise" : "Ajouter une entreprise"}
                </h2>
                <p className="font-body-md text-body-md text-on-surface-variant">
                  Renseignez les informations du tenant et son forfait. Le référent reçoit
                  automatiquement un compte administrateur : sa première connexion se fait par code
                  reçu par e-mail ou SMS, puis il définit son propre mot de passe.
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
                  ["nom", "Nom", "text", "ex. Clinique de Mamoudzou", true],
                  ["siret", "SIRET", "text", "14 chiffres", false],
                  [
                    "adresse",
                    "Adresse",
                    "text",
                    "12 rue des Bougainvilliers, 97600 Mamoudzou",
                    true,
                  ],
                  ["contactPrenom", "Prénom du référent", "text", "ex. Amina", true],
                  ["contactNom", "Nom du référent", "text", "ex. Abdallah", true],
                  ["contactEmail", "Email du référent", "email", "contact@entreprise.fr", true],
                  ["contactTelephone", "Téléphone du référent", "tel", "+262 639 00 00 00", true],
                ] as const
              ).map(([field, label, type, placeholder, required]) => (
                <label
                  className={`flex flex-col gap-xs ${field === "adresse" ? "md:col-span-2" : ""}`}
                  key={field}
                >
                  <span className="font-label-md text-label-md text-on-surface">{label}</span>
                  <input
                    className="rounded-lg border border-outline-variant bg-surface-container-low px-sm py-sm text-body-md text-on-surface outline-none focus:border-primary focus:ring-2 focus:ring-primary/20"
                    maxLength={field === "nom" ? 120 : field === "adresse" ? 200 : undefined}
                    minLength={
                      field === "nom"
                        ? 2
                        : field === "adresse"
                          ? 3
                          : field === "contactTelephone"
                            ? 3
                            : undefined
                    }
                    pattern={field === "siret" ? "[0-9]{14}" : undefined}
                    placeholder={placeholder}
                    required={required && !(editingCompany && field.startsWith("contact"))}
                    type={type}
                    value={form[field]}
                    onChange={(event) => setForm({ ...form, [field]: event.target.value })}
                  />
                </label>
              ))}
              <label className="flex flex-col gap-xs">
                <span className="font-label-md text-label-md text-on-surface">Code tenant</span>
                <input
                  className="rounded-lg border border-outline-variant bg-surface-container-low px-sm py-sm text-body-md text-on-surface outline-none focus:border-primary focus:ring-2 focus:ring-primary/20"
                  maxLength={50}
                  minLength={2}
                  placeholder="ex. clinique-de-mamoudzou"
                  required={!editingCompany}
                  type="text"
                  value={form.code}
                  onChange={(event) => setForm({ ...form, code: event.target.value })}
                />
              </label>
              <label className="flex flex-col gap-xs">
                <span className="font-label-md text-label-md text-on-surface">Forfait</span>
                <select
                  className="rounded-lg border border-outline-variant bg-surface-container-low px-sm py-sm text-body-md text-on-surface outline-none focus:border-primary"
                  required
                  value={form.forfait}
                  onChange={(event) => setForm({ ...form, forfait: event.target.value })}
                >
                  <option value="">Sélectionner un forfait</option>
                  {availablePlans.map((plan) => {
                    const raw = plan as Record<string, unknown>;
                    const monthlyPriceValue = Number(raw["monthly_price"]);
                    const monthlyPrice =
                      !Number.isNaN(monthlyPriceValue) && monthlyPriceValue > 0
                        ? ` — ${monthlyPriceValue}€/mois`
                        : "";
                    return (
                      <option key={plan.id} value={plan.id}>
                        {plan.name}
                        {monthlyPrice}
                      </option>
                    );
                  })}
                </select>
              </label>
              <label className="flex flex-col gap-xs">
                <span className="font-label-md text-label-md text-on-surface">
                  Expiration de l'abonnement
                </span>
                <input
                  className="rounded-lg border border-outline-variant bg-surface-container-low px-sm py-sm text-body-md text-on-surface outline-none focus:border-primary focus:ring-2 focus:ring-primary/20"
                  required={!editingCompany}
                  type="date"
                  value={form.expiresOn}
                  onChange={(event) => setForm({ ...form, expiresOn: event.target.value })}
                />
              </label>
              <label className="flex flex-col gap-xs">
                <span className="font-label-md text-label-md text-on-surface">Statut</span>
                <select
                  className="rounded-lg border border-outline-variant bg-surface-container-low px-sm py-sm text-body-md text-on-surface outline-none focus:border-primary"
                  required
                  value={form.status}
                  onChange={(event) =>
                    setForm({ ...form, status: event.target.value as TenantForm["status"] })
                  }
                >
                  {Object.entries(statusLabels).map(([value, label]) => (
                    <option key={value} value={value}>
                      {label}
                    </option>
                  ))}
                </select>
              </label>
            </div>
            <div className="mt-lg rounded-xl bg-surface-container-low p-md">
              <h3 className="font-headline-md text-headline-md text-on-surface">
                Configuration paie
              </h3>
              <div className="mt-md grid grid-cols-1 gap-md md:grid-cols-2">
                <label className="flex flex-col gap-xs">
                  <span className="font-label-md text-label-md text-on-surface">
                    Logiciel de paie
                  </span>
                  <select
                    className="rounded-lg border border-outline-variant bg-surface px-sm py-sm"
                    value={form.logicielCible}
                    onChange={(event) =>
                      setForm({
                        ...form,
                        logicielCible: event.target.value as TenantForm["logicielCible"],
                      })
                    }
                  >
                    <option value="generique">Générique</option>
                    <option value="silae">Silae</option>
                    <option value="sage100">Sage 100</option>
                    <option value="sage_bc">Sage Business Cloud</option>
                    <option value="payfit">PayFit</option>
                  </select>
                </label>
                <label className="flex flex-col gap-xs">
                  <span className="font-label-md text-label-md text-on-surface">
                    Mode de gestion
                  </span>
                  <select
                    className="rounded-lg border border-outline-variant bg-surface px-sm py-sm"
                    value={form.modeGestion}
                    onChange={(event) =>
                      setForm({
                        ...form,
                        modeGestion: event.target.value as TenantForm["modeGestion"],
                      })
                    }
                  >
                    <option value="">Non renseigné</option>
                    <option value="interne">Interne</option>
                    <option value="expert_comptable">Expert-comptable</option>
                  </select>
                </label>
                <label className="flex flex-col gap-xs">
                  <span className="font-label-md text-label-md text-on-surface">
                    Début des heures de nuit
                  </span>
                  <input
                    className="rounded-lg border border-outline-variant bg-surface px-sm py-sm"
                    type="time"
                    value={form.nuitDebut}
                    onChange={(event) => setForm({ ...form, nuitDebut: event.target.value })}
                  />
                </label>
                <label className="flex flex-col gap-xs">
                  <span className="font-label-md text-label-md text-on-surface">
                    Fin des heures de nuit
                  </span>
                  <input
                    className="rounded-lg border border-outline-variant bg-surface px-sm py-sm"
                    type="time"
                    value={form.nuitFin}
                    onChange={(event) => setForm({ ...form, nuitFin: event.target.value })}
                  />
                </label>
              </div>
              <div className="mt-md flex flex-col gap-sm">
                <div className="flex items-center justify-between">
                  <span className="font-label-md text-label-md text-on-surface">
                    Dossiers de paie
                  </span>
                  <button
                    className="rounded-full bg-primary px-sm py-xs text-caption text-on-primary"
                    onClick={() =>
                      setForm({
                        ...form,
                        dossiers: [...form.dossiers, { numero: "", etablissements: [""] }],
                      })
                    }
                    type="button"
                  >
                    Ajouter un dossier
                  </button>
                </div>
                {form.dossiers.map((dossier, dossierIndex) => (
                  <div className="rounded-lg bg-surface p-sm" key={`dossier-${dossierIndex}`}>
                    <div className="flex items-end gap-sm">
                      <label className="flex flex-1 flex-col gap-xs">
                        <span className="text-caption text-on-surface-variant">
                          Numéro de dossier
                        </span>
                        <input
                          className="rounded-lg border border-outline-variant bg-surface-container-low px-sm py-xs"
                          placeholder="ex. DOSSIER-001"
                          required
                          value={dossier.numero}
                          onChange={(event) =>
                            setForm({
                              ...form,
                              dossiers: form.dossiers.map((item, index) =>
                                index === dossierIndex
                                  ? { ...item, numero: event.target.value }
                                  : item,
                              ),
                            })
                          }
                        />
                      </label>
                      <button
                        aria-label="Supprimer un dossier"
                        className="rounded-full p-xs text-error hover:bg-error-container"
                        onClick={() =>
                          setForm({
                            ...form,
                            dossiers: form.dossiers.filter((_, index) => index !== dossierIndex),
                          })
                        }
                        title="Supprimer un dossier"
                        type="button"
                      >
                        <Trash2 className="size-5" />
                      </button>
                    </div>
                    <div className="mt-sm flex flex-wrap gap-xs">
                      {dossier.etablissements.map((code, codeIndex) => (
                        <input
                          className="w-40 rounded-lg border border-outline-variant bg-surface-container-low px-sm py-xs"
                          key={`code-${dossierIndex}-${codeIndex}`}
                          placeholder="Code établissement"
                          value={code}
                          onChange={(event) =>
                            setForm({
                              ...form,
                              dossiers: form.dossiers.map((item, index) =>
                                index === dossierIndex
                                  ? {
                                      ...item,
                                      etablissements: item.etablissements.map(
                                        (entry, entryIndex) =>
                                          entryIndex === codeIndex ? event.target.value : entry,
                                      ),
                                    }
                                  : item,
                              ),
                            })
                          }
                        />
                      ))}
                      <button
                        className="rounded-full bg-surface-container-high px-sm py-xs text-caption text-on-surface"
                        onClick={() =>
                          setForm({
                            ...form,
                            dossiers: form.dossiers.map((item, index) =>
                              index === dossierIndex
                                ? { ...item, etablissements: [...item.etablissements, ""] }
                                : item,
                            ),
                          })
                        }
                        type="button"
                      >
                        Ajouter un établissement
                      </button>
                    </div>
                  </div>
                ))}
              </div>
            </div>
            {editingCompany && (
              <div className="mt-lg rounded-xl bg-surface-container-low p-md">
                <h3 className="font-headline-md text-headline-md text-on-surface">
                  Gestion de l'abonnement
                </h3>
                <div className="mt-md grid grid-cols-1 gap-md md:grid-cols-2">
                  <label className="flex flex-col gap-xs">
                    <span className="font-label-md text-label-md text-on-surface">
                      Forfait de remplacement
                    </span>
                    <select
                      className="rounded-lg border border-outline-variant bg-surface px-sm py-sm"
                      value={form.forfait}
                      onChange={(event) => setForm({ ...form, forfait: event.target.value })}
                    >
                      <option value="">Sélectionner un forfait</option>
                      {availablePlans.map((plan) => (
                        <option key={plan.id} value={plan.id}>
                          {plan.name}
                        </option>
                      ))}
                    </select>
                  </label>
                  <div className="flex flex-wrap items-end gap-sm">
                    <button
                      className="rounded-full bg-primary px-md py-sm text-caption text-on-primary disabled:opacity-50"
                      disabled={changePlanMutation.status === "pending" || !form.forfait}
                      onClick={() => void handleChangePlan()}
                      type="button"
                    >
                      Changer forfait
                    </button>
                    <button
                      className="rounded-full bg-surface-container-high px-md py-sm text-caption text-on-surface disabled:opacity-50"
                      disabled={renewMutation.status === "pending"}
                      onClick={() => void handleRenew()}
                      type="button"
                    >
                      Renouveler 30 jours
                    </button>
                    <button
                      className="rounded-full bg-error-container px-md py-sm text-caption text-on-error-container disabled:opacity-50"
                      disabled={updateMutation.status === "pending"}
                      onClick={() => void toggleCompanyStatus()}
                      type="button"
                    >
                      {form.status === "inactive" ? "Réactiver" : "Désactiver"}
                    </button>
                  </div>
                </div>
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
                className="rounded-full bg-primary px-lg py-sm font-label-md text-label-md text-on-primary hover:bg-primary-container"
                type="submit"
              >
                {editingCompany ? "Enregistrer les modifications" : "Créer l'entreprise"}
              </button>
            </div>
          </form>
        </div>
      )}
    </AdminLayout>
  );
}

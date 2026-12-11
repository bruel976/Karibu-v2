import { createFileRoute } from "@tanstack/react-router";
import { useEffect, useMemo, useState, type FormEvent } from "react";
import { Pencil, Trash2, UserPlus, UserX, X } from "lucide-react";
import { AdminLayout } from "@/components/AdminLayout";
import { useSafeTeamMembers } from "@/api/hooks/safe-hooks";
import {
  useCreateTeamMember,
  useUpdateTeamMember,
  useHardDeleteTeamMember,
} from "@/api/hooks/mutations";
import type { TeamUser, UserCreateRequest } from "@/api/types";

type EmployeeRole = "employee" | "tenant_admin";
type EmployeeStatus = "actif" | "inactif" | "invitation";
type Payroll = {
  matricule: string;
  typeContrat: "" | "temps_plein" | "temps_partiel";
  quotaHeures: string;
  quotaPeriode: "" | "mensuel" | "hebdomadaire";
  etablissement: string;
  heureDebut: string;
};
type Employee = {
  id: string;
  nom: string;
  prenom: string;
  telephone: string;
  email: string;
  role: EmployeeRole;
  status: EmployeeStatus;
  paie?: Payroll | undefined;
};

const EMPTY_PAYROLL: Payroll = {
  matricule: "",
  typeContrat: "",
  quotaHeures: "",
  quotaPeriode: "",
  etablissement: "",
  heureDebut: "",
};

const EMPTY_FORM = {
  nom: "",
  prenom: "",
  telephone: "",
  email: "",
  role: "employee" as EmployeeRole,
  paie: EMPTY_PAYROLL,
};

function roleLabel(role: EmployeeRole) {
  return { employee: "Employé", tenant_admin: "Administrateur" }[role];
}

function hasPayrollData(paie: Payroll) {
  return Object.values(paie).some(Boolean);
}

function parseName(name: string): { prenom: string; nom: string } {
  const parts = name.trim().split(/\s+/);
  if (parts.length === 0) return { prenom: "", nom: "" };
  if (parts.length === 1) return { prenom: parts[0] ?? "", nom: "" };
  const prenom = parts[0] ?? "";
  const nom = parts.slice(1).join(" ");
  return { prenom, nom };
}

function toUiEmployee(apiUser: TeamUser): Employee {
  const raw = apiUser as TeamUser & Record<string, unknown>;
  const fullName =
    typeof raw["full_name"] === "string" && raw["full_name"]
      ? raw["full_name"]
      : typeof raw["first_name"] === "string" || typeof raw["last_name"] === "string"
        ? `${typeof raw["first_name"] === "string" ? raw["first_name"] : ""} ${
            typeof raw["last_name"] === "string" ? raw["last_name"] : ""
          }`.trim()
        : typeof raw.name === "string"
          ? raw.name
          : "";
  const { prenom, nom } = parseName(fullName);
  const role =
    typeof raw.role === "string" && ["employee", "tenant_admin"].includes(raw.role)
      ? (raw.role as EmployeeRole)
      : "employee";
  const rawStatus = String(raw["status"] ?? "").toLowerCase();
  const status: EmployeeStatus =
    rawStatus === "actif" || rawStatus === "active"
      ? "actif"
      : rawStatus === "inactif" || rawStatus === "inactive"
        ? "inactif"
        : "invitation";

  const paieCandidate: Payroll = {
    matricule: typeof raw["payroll_number"] === "string" ? raw["payroll_number"] : "",
    typeContrat: (typeof raw["payroll_contract_type"] === "string"
      ? raw["payroll_contract_type"]
      : "") as Payroll["typeContrat"],
    quotaHeures:
      typeof raw["payroll_quota_minutes"] === "number"
        ? String(Math.round((raw["payroll_quota_minutes"] / 60) * 100) / 100)
        : typeof raw["payroll_quota_minutes"] === "string"
          ? String(Math.round((Number(raw["payroll_quota_minutes"]) / 60) * 100) / 100)
          : "",
    quotaPeriode: (typeof raw["payroll_quota_period"] === "string"
      ? raw["payroll_quota_period"]
      : "") as Payroll["quotaPeriode"],
    etablissement:
      typeof raw["payroll_establishment"] === "string" ? raw["payroll_establishment"] : "",
    // Heure de début propre à l'employé : elle prime sur celle du tenant pour
    // mesurer le retard (horaires décalés, nuit).
    heureDebut:
      typeof raw["standard_start_time"] === "string" ? raw["standard_start_time"].slice(0, 5) : "",
  };
  const paie: Payroll | undefined = hasPayrollData(paieCandidate) ? paieCandidate : undefined;

  return {
    id: raw.id,
    nom,
    prenom,
    telephone: typeof raw["phone"] === "string" ? raw["phone"] : "",
    email: raw.email,
    role,
    status,
    paie,
  };
}

function toApiEmployee(form: typeof EMPTY_FORM, isCreating: boolean): UserCreateRequest {
  const payload: UserCreateRequest = {
    first_name: form.prenom.trim(),
    last_name: form.nom.trim(),
    email: form.email.trim(),
    phone: form.telephone.trim(),
    role: form.role,
    payroll_number: form.paie.matricule || undefined,
    payroll_contract_type: form.paie.typeContrat || undefined,
    payroll_quota_minutes: form.paie.quotaHeures
      ? Math.round(Number(form.paie.quotaHeures) * 60)
      : undefined,
    payroll_quota_period: form.paie.quotaPeriode || undefined,
    payroll_establishment: form.paie.etablissement || undefined,
    standard_start_time: form.paie.heureDebut || undefined,
  };
  // Création sans mot de passe : la première connexion se fait par code OTP
  // (le backend ne l'envoie qu'aux comptes actifs).
  if (isCreating) {
    payload["status"] = "active";
  }
  return payload;
}

export const Route = createFileRoute("/employes")({
  component: Employes,
  head: () => ({
    meta: [
      { title: "Employés — Karibu Dagoni" },
      { name: "description", content: "Gestion des employés, rôles et configuration paie." },
    ],
  }),
});

function Employes() {
  const {
    data,
    status,
    isUsingFallback,
    execute: refetch,
  } = useSafeTeamMembers({
    page: 1,
    per_page: 100,
  });
  const createMutation = useCreateTeamMember();
  const updateMutation = useUpdateTeamMember();
  const hardDeleteMutation = useHardDeleteTeamMember();

  const [isOpen, setIsOpen] = useState(false);
  const [editing, setEditing] = useState<Employee | null>(null);
  const [form, setForm] = useState(EMPTY_FORM);
  const [query, setQuery] = useState("");
  const [statusFilter, setStatusFilter] = useState<"" | EmployeeStatus>("");
  const [notice, setNotice] = useState("");

  const allMembers = useMemo<Employee[]>(() => (data?.data ?? []).map(toUiEmployee), [data]);
  const employees = useMemo(
    () => allMembers.filter((member) => member.role === "employee"),
    [allMembers],
  );

  useEffect(() => {
    if (!notice) return;
    const timer = setTimeout(() => setNotice(""), 5000);
    return () => clearTimeout(timer);
  }, [notice]);

  const openForm = (employee?: Employee) => {
    setEditing(employee ?? null);
    setForm(
      employee
        ? {
            nom: employee.nom,
            prenom: employee.prenom,
            telephone: employee.telephone,
            email: employee.email,
            role: employee.role,
            paie: employee.paie ?? EMPTY_PAYROLL,
          }
        : EMPTY_FORM,
    );
    setIsOpen(true);
  };

  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    const telephone = form.telephone.trim();
    if (!/^\+?[0-9]{8,15}$/.test(telephone)) {
      setNotice("Le téléphone doit contenir 8 à 15 chiffres, avec un + optionnel.");
      return;
    }

    try {
      if (editing) {
        await updateMutation.execute(editing.id, toApiEmployee(form, false));
        setNotice(`${form.prenom} ${form.nom} a été modifié avec succès.`);
      } else {
        await createMutation.execute(toApiEmployee(form, true));
        setNotice(
          `${form.prenom} ${form.nom} a été ajouté. Un compte sans mot de passe a été créé : la première connexion se fait par code reçu par e-mail ou SMS.`,
        );
      }
      setIsOpen(false);
      void refetch();
    } catch (error) {
      setNotice(
        error instanceof Error
          ? error.message
          : "Une erreur est survenue lors de l'enregistrement.",
      );
    }
  };

  const toggleEmployeeStatus = async (employee: Employee) => {
    const nextStatus = employee.status === "actif" ? "inactive" : "active";
    try {
      await updateMutation.execute(employee.id, { status: nextStatus });
      setNotice(
        nextStatus === "inactive"
          ? `${employee.prenom} ${employee.nom} a été désactivé.`
          : `${employee.prenom} ${employee.nom} a été réactivé.`,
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

  const handleDelete = async (employee: Employee) => {
    if (!window.confirm("Cette suppression est définitive. Continuer ?")) return;
    try {
      await hardDeleteMutation.execute(employee.id);
      setNotice(`${employee.prenom} ${employee.nom} a été supprimé.`);
      void refetch();
    } catch (error) {
      setNotice(
        error instanceof Error ? error.message : "Une erreur est survenue lors de la suppression.",
      );
    }
  };

  const filteredEmployees = useMemo(
    () =>
      employees
        .filter((employee) =>
          `${employee.prenom} ${employee.nom} ${employee.email} ${employee.telephone} ${roleLabel(employee.role)}`
            .toLowerCase()
            .includes(query.toLowerCase()),
        )
        .filter((employee) => !statusFilter || employee.status === statusFilter),
    [employees, query, statusFilter],
  );

  const isLoading =
    status === "pending" ||
    createMutation.status === "pending" ||
    updateMutation.status === "pending" ||
    hardDeleteMutation.status === "pending";

  return (
    <AdminLayout allowedRoles={["tenant_admin"]}>
      <div className="min-h-screen px-lg py-xl">
        <div className="mx-auto flex max-w-container-max flex-col gap-lg">
          <header className="flex flex-col justify-between gap-md md:flex-row md:items-end">
            <div>
              <h1 className="font-display-lg text-display-lg text-primary">Gestion des employés</h1>
              <p className="mt-xs font-body-lg text-on-surface-variant">
                Gérez les membres, leurs rôles, disponibilités et informations de paie.
              </p>
            </div>
            <button
              className="flex items-center gap-xs rounded-full bg-primary px-lg py-sm text-on-primary"
              onClick={() => openForm()}
              type="button"
            >
              <UserPlus className="size-5" /> Ajouter un membre
            </button>
          </header>

          {isUsingFallback && (
            <div className="rounded-xl bg-warning-container p-md text-body-md text-on-warning-container">
              Mode démonstration : les données affichées sont temporaires car l'API n'est pas
              joignable.
            </div>
          )}

          {notice && (
            <div className="rounded-lg bg-secondary-fixed/30 px-md py-sm text-on-surface">
              {notice}
            </div>
          )}

          <section className="overflow-hidden rounded-xl bg-surface-container-lowest shadow-sm">
            <div className="flex flex-col gap-sm border-b border-outline-variant/20 p-md md:flex-row">
              <input
                aria-label="Rechercher un employé"
                className="flex-1 rounded-lg bg-surface-container-low px-md py-sm outline-none focus:ring-2 focus:ring-primary/20"
                placeholder="Rechercher un employé..."
                value={query}
                onChange={(event) => setQuery(event.target.value)}
              />
              <select
                aria-label="Filtrer les employés par statut"
                className="rounded-lg bg-surface-container-low px-md py-sm outline-none focus:ring-2 focus:ring-primary/20"
                value={statusFilter}
                onChange={(event) => setStatusFilter(event.target.value as "" | EmployeeStatus)}
              >
                <option value="">Tous les statuts</option>
                <option value="actif">Actifs</option>
                <option value="inactif">Inactifs</option>
                <option value="invitation">Invitations en attente</option>
              </select>
            </div>
            {isLoading ? (
              <div className="p-xl text-center text-body-md text-on-surface-variant">
                Chargement des employés…
              </div>
            ) : filteredEmployees.length === 0 ? (
              <div className="p-xl text-center text-body-md text-on-surface-variant">
                Aucun employé.
              </div>
            ) : (
              <table className="w-full text-left">
                <thead className="bg-surface-container-low">
                  <tr>
                    {["Membre", "Rôle", "Téléphone", "Email", "Statut", ""].map((heading) => (
                      <th
                        className="px-md py-sm font-label-md text-on-surface-variant"
                        key={heading}
                      >
                        {heading}
                      </th>
                    ))}
                  </tr>
                </thead>
                <tbody>
                  {filteredEmployees.map((employee) => (
                    <tr className="border-t border-outline-variant/20" key={employee.id}>
                      <td className="px-md py-md font-headline-md text-on-surface">
                        {employee.prenom} {employee.nom}
                      </td>
                      <td className="px-md py-md text-on-surface-variant">
                        {roleLabel(employee.role)}
                      </td>
                      <td className="px-md py-md text-on-surface-variant">{employee.telephone}</td>
                      <td className="px-md py-md text-on-surface-variant">
                        {employee.email || "Non renseigné"}
                      </td>
                      <td className="px-md py-md">
                        <span
                          className={`rounded-full px-sm py-xs text-caption ${
                            employee.status === "actif"
                              ? "bg-secondary-fixed/40 text-on-secondary-fixed"
                              : "bg-surface-container-high text-on-surface-variant"
                          }`}
                        >
                          {employee.status === "actif"
                            ? "Actif"
                            : employee.status === "inactif"
                              ? "Inactif"
                              : "Invitation en attente"}
                        </span>
                      </td>
                      <td className="whitespace-nowrap px-md py-md text-right">
                        <button
                          aria-label="Modifier l'employé"
                          className="rounded-full p-xs text-on-surface-variant hover:bg-surface-container-high hover:text-primary"
                          onClick={() => openForm(employee)}
                          title="Modifier"
                          type="button"
                        >
                          <Pencil className="size-5" />
                        </button>
                        <button
                          aria-label={
                            employee.status === "actif"
                              ? "Désactiver l'employé"
                              : "Réactiver l'employé"
                          }
                          className="rounded-full p-xs text-on-surface-variant hover:bg-error-container hover:text-error"
                          disabled={updateMutation.status === "pending"}
                          onClick={() => void toggleEmployeeStatus(employee)}
                          title={employee.status === "actif" ? "Désactiver" : "Réactiver"}
                          type="button"
                        >
                          <UserX className="size-5" />
                        </button>
                        <button
                          aria-label="Supprimer définitivement l'employé"
                          className="rounded-full p-xs text-error hover:bg-error-container"
                          onClick={() => handleDelete(employee)}
                          title="Supprimer définitivement"
                          type="button"
                        >
                          <Trash2 className="size-5" />
                        </button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            )}
          </section>
        </div>
      </div>
      {isOpen && (
        <div className="fixed inset-0 z-[60] flex items-center justify-center overflow-y-auto bg-on-surface/40 px-md py-lg">
          <form
            className="my-auto w-full max-w-2xl rounded-2xl bg-surface p-lg shadow-2xl"
            onSubmit={submit}
          >
            <div className="mb-lg flex items-start justify-between">
              <div>
                <h2 className="font-headline-lg text-headline-lg text-on-surface">
                  {editing ? "Modifier l'employé" : "Ajouter un membre"}
                </h2>
                <p className="font-body-md text-on-surface-variant">
                  Les champs paie restent facultatifs. Le compte est créé sans mot de passe : la
                  première connexion se fait par code reçu par e-mail ou SMS, puis la personne
                  définit son propre mot de passe.
                </p>
              </div>
              <button
                aria-label="Fermer le formulaire"
                className="rounded-full p-xs text-on-surface-variant hover:bg-surface-container-high"
                onClick={() => setIsOpen(false)}
                type="button"
              >
                <X className="size-5" />
              </button>
            </div>
            <div className="grid gap-md md:grid-cols-2">
              <label className="flex flex-col gap-xs">
                <span>Nom</span>
                <input
                  className="rounded-lg border border-outline-variant bg-surface-container-low p-sm"
                  maxLength={120}
                  placeholder="ex. M'Bae"
                  required
                  value={form.nom}
                  onChange={(event) => setForm({ ...form, nom: event.target.value })}
                />
              </label>
              <label className="flex flex-col gap-xs">
                <span>Prénom</span>
                <input
                  className="rounded-lg border border-outline-variant bg-surface-container-low p-sm"
                  maxLength={120}
                  placeholder="ex. Fatima"
                  required
                  value={form.prenom}
                  onChange={(event) => setForm({ ...form, prenom: event.target.value })}
                />
              </label>
              <label className="flex flex-col gap-xs">
                <span>Téléphone</span>
                <input
                  className="rounded-lg border border-outline-variant bg-surface-container-low p-sm"
                  pattern="^\+?[0-9]{8,15}$"
                  placeholder="+262639000000"
                  required
                  value={form.telephone}
                  onChange={(event) => setForm({ ...form, telephone: event.target.value })}
                />
              </label>
              <label className="flex flex-col gap-xs">
                <span>Rôle</span>
                <select
                  className="rounded-lg border border-outline-variant bg-surface-container-low p-sm"
                  value={form.role}
                  onChange={(event) =>
                    setForm({ ...form, role: event.target.value as EmployeeRole })
                  }
                >
                  <option value="employee">Employé</option>
                  <option value="tenant_admin">Administrateur</option>
                </select>
              </label>
              <label className="flex flex-col gap-xs md:col-span-2">
                <span>Email</span>
                <input
                  className="rounded-lg border border-outline-variant bg-surface-container-low p-sm"
                  placeholder="prenom.nom@entreprise.fr"
                  required
                  type="email"
                  value={form.email}
                  onChange={(event) => setForm({ ...form, email: event.target.value })}
                />
              </label>
            </div>
            <div className="mt-lg rounded-xl bg-surface-container-low p-md">
              <h3 className="font-headline-md text-headline-md text-on-surface">
                Configuration paie
              </h3>
              <div className="mt-md grid gap-md md:grid-cols-2">
                <label className="flex flex-col gap-xs">
                  <span>Matricule paie</span>
                  <input
                    className="rounded-lg border border-outline-variant bg-surface p-sm"
                    maxLength={60}
                    placeholder="ex. MAT-001"
                    value={form.paie.matricule}
                    onChange={(event) =>
                      setForm({ ...form, paie: { ...form.paie, matricule: event.target.value } })
                    }
                  />
                </label>
                <label className="flex flex-col gap-xs">
                  <span>Type de contrat</span>
                  <select
                    className="rounded-lg border border-outline-variant bg-surface p-sm"
                    value={form.paie.typeContrat}
                    onChange={(event) =>
                      setForm({
                        ...form,
                        paie: {
                          ...form.paie,
                          typeContrat: event.target.value as Payroll["typeContrat"],
                        },
                      })
                    }
                  >
                    <option value="">Non renseigné</option>
                    <option value="temps_plein">Temps plein</option>
                    <option value="temps_partiel">Temps partiel</option>
                  </select>
                </label>
                <label className="flex flex-col gap-xs">
                  <span>Quota (heures)</span>
                  <input
                    className="rounded-lg border border-outline-variant bg-surface p-sm"
                    min="0"
                    placeholder="ex. 151,67"
                    step="0.01"
                    type="number"
                    value={form.paie.quotaHeures}
                    onChange={(event) =>
                      setForm({ ...form, paie: { ...form.paie, quotaHeures: event.target.value } })
                    }
                  />
                </label>
                <label className="flex flex-col gap-xs">
                  <span>Période du quota</span>
                  <select
                    className="rounded-lg border border-outline-variant bg-surface p-sm"
                    value={form.paie.quotaPeriode}
                    onChange={(event) =>
                      setForm({
                        ...form,
                        paie: {
                          ...form.paie,
                          quotaPeriode: event.target.value as Payroll["quotaPeriode"],
                        },
                      })
                    }
                  >
                    <option value="">Non renseigné</option>
                    <option value="mensuel">Mensuel</option>
                    <option value="hebdomadaire">Hebdomadaire</option>
                  </select>
                </label>
                <label className="flex flex-col gap-xs">
                  <span>Heure de début standard (optionnel)</span>
                  <input
                    className="rounded-lg border border-outline-variant bg-surface p-sm"
                    type="time"
                    value={form.paie.heureDebut}
                    onChange={(event) =>
                      setForm({
                        ...form,
                        paie: { ...form.paie, heureDebut: event.target.value },
                      })
                    }
                  />
                  <span className="text-caption text-on-surface-variant">
                    Prime sur l'heure de l'entreprise pour mesurer le retard : utile pour les
                    horaires décalés ou de nuit. Laisser vide pour suivre le réglage général.
                  </span>
                </label>
                <label className="flex flex-col gap-xs md:col-span-2">
                  <span>Établissement</span>
                  <input
                    className="rounded-lg border border-outline-variant bg-surface p-sm"
                    maxLength={120}
                    placeholder="ex. Établissement Mamoudzou"
                    value={form.paie.etablissement}
                    onChange={(event) =>
                      setForm({
                        ...form,
                        paie: { ...form.paie, etablissement: event.target.value },
                      })
                    }
                  />
                </label>
              </div>
            </div>
            <div className="mt-lg flex justify-end gap-sm">
              <button
                className="rounded-full px-md py-sm"
                onClick={() => setIsOpen(false)}
                type="button"
              >
                Annuler
              </button>
              <button className="rounded-full bg-primary px-lg py-sm text-on-primary" type="submit">
                Enregistrer
              </button>
            </div>
          </form>
        </div>
      )}
    </AdminLayout>
  );
}

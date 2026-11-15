import { createFileRoute } from "@tanstack/react-router";
import { useEffect, useMemo, useState, type FormEvent } from "react";
import { AdminLayout } from "@/components/AdminLayout";
import { useSafeAdminTenants, useSafeTeamMembers } from "@/api/hooks/safe-hooks";
import {
  useCreateTeamMember,
  useUpdateTeamMember,
  useDeleteTeamMember,
} from "@/api/hooks/mutations";
import type { TeamUser as ApiUser, Tenant as ApiTenant, UserCreateRequest } from "@/api/types";
import { Pencil, Search, Trash2, UserPlus, Users, X } from "lucide-react";

type UserRole = "super_admin" | "tenant_admin" | "employee";
type UserStatus = "active" | "inactive" | "invited";

type PlatformUser = {
  id: string;
  firstName: string;
  lastName: string;
  fullName: string;
  email: string;
  phone: string;
  role: UserRole;
  status: UserStatus;
  tenantId?: string | undefined;
  tenantName?: string | undefined;
  lastLoginAt?: string | undefined;
  passwordResetRequired: boolean;
};

type UserForm = {
  prenom: string;
  nom: string;
  email: string;
  telephone: string;
  role: UserRole | "";
  entrepriseId: string;
  motDePasse: string;
  exigerChangementMotDePasse: boolean;
  statut: "active" | "inactive";
};

const EMPTY_USER_FORM: UserForm = {
  prenom: "",
  nom: "",
  email: "",
  telephone: "",
  role: "",
  entrepriseId: "",
  motDePasse: "",
  exigerChangementMotDePasse: false,
  statut: "active",
};

const roleLabels: Record<UserRole, string> = {
  super_admin: "Super admin",
  tenant_admin: "Admin entreprise",
  employee: "Employé",
};

const statusLabels: Record<UserStatus, string> = {
  active: "Actif",
  inactive: "Inactif",
  invited: "Invité",
};

function toUiUser(apiUser: ApiUser): PlatformUser {
  const raw = apiUser as ApiUser & Record<string, unknown>;
  const rawRole = String(raw.role ?? "").toLowerCase();
  const role: UserRole =
    rawRole === "super_admin" || rawRole === "tenant_admin" || rawRole === "employee"
      ? rawRole
      : "employee";
  const rawStatus = String(raw["status"] ?? "active").toLowerCase();
  const status: UserStatus =
    rawStatus === "inactive" || rawStatus === "invited" ? rawStatus : "active";
  const firstName = typeof raw["first_name"] === "string" ? raw["first_name"] : "";
  const lastName = typeof raw["last_name"] === "string" ? raw["last_name"] : "";
  const fullName =
    typeof raw["full_name"] === "string" && raw["full_name"]
      ? raw["full_name"]
      : `${firstName} ${lastName}`.trim() || (typeof raw.name === "string" ? raw.name : "-");
  const rawTenant = raw["tenant"];
  const tenant =
    rawTenant && typeof rawTenant === "object"
      ? (rawTenant as Pick<ApiTenant, "id" | "name"> & Record<string, unknown>)
      : null;

  return {
    id: raw.id,
    firstName,
    lastName,
    fullName,
    email: typeof raw.email === "string" ? raw.email : "",
    phone: typeof raw["phone"] === "string" ? raw["phone"] : "",
    role,
    status,
    tenantId:
      typeof raw["tenant_id"] === "string"
        ? raw["tenant_id"]
        : tenant && typeof tenant.id === "string"
          ? tenant.id
          : undefined,
    tenantName: tenant && typeof tenant.name === "string" ? tenant.name : undefined,
    lastLoginAt: typeof raw["last_login_at"] === "string" ? raw["last_login_at"] : undefined,
    passwordResetRequired: raw["password_reset_required"] === true,
  };
}

function userToForm(user: PlatformUser): UserForm {
  return {
    ...EMPTY_USER_FORM,
    prenom: user.firstName,
    nom: user.lastName,
    email: user.email,
    telephone: user.phone,
    role: user.role,
    entrepriseId: user.tenantId ?? "",
    exigerChangementMotDePasse: user.passwordResetRequired,
    statut: user.status === "inactive" ? "inactive" : "active",
  };
}

function toApiUserPayload(form: UserForm, isEditing: boolean): UserCreateRequest {
  const payload: UserCreateRequest = {
    first_name: form.prenom,
    last_name: form.nom,
    email: form.email,
    phone: form.telephone,
    password_reset_required: form.exigerChangementMotDePasse,
  };
  if (form.role) {
    payload["role"] = form.role;
  }
  if (form.role !== "super_admin" && form.entrepriseId) {
    payload["tenant_id"] = form.entrepriseId;
  }
  if (form.motDePasse) {
    payload["password"] = form.motDePasse;
  }
  if (isEditing) {
    payload["status"] = form.statut;
  }
  return payload;
}

function formatLastLogin(isoDate: string | undefined): string {
  if (!isoDate) return "Jamais";
  const date = new Date(isoDate);
  if (Number.isNaN(date.getTime())) return "Jamais";
  const pad = (value: number) => String(value).padStart(2, "0");
  return `${pad(date.getDate())}/${pad(date.getMonth() + 1)}/${date.getFullYear()} ${pad(date.getHours())}:${pad(date.getMinutes())}`;
}

export const Route = createFileRoute("/utilisateurs")({
  component: Utilisateurs,
  head: () => ({
    meta: [
      { title: "Utilisateurs — Karibu Dagoni" },
      {
        name: "description",
        content:
          "Gestion des comptes de la plateforme : entreprises rattachées, identifiants de connexion et rôles.",
      },
      { property: "og:title", content: "Utilisateurs — Karibu Dagoni" },
      {
        property: "og:description",
        content:
          "Gestion des comptes de la plateforme : entreprises rattachées, identifiants de connexion et rôles.",
      },
      { property: "og:url", content: "/utilisateurs" },
    ],
    links: [{ rel: "canonical", href: "/utilisateurs" }],
  }),
});

function Utilisateurs() {
  const {
    data,
    status,
    isUsingFallback,
    execute: refetch,
  } = useSafeTeamMembers({ page: 1, per_page: 100 });
  const { data: tenantsData } = useSafeAdminTenants({ page: 1, per_page: 100 });
  const createMutation = useCreateTeamMember();
  const updateMutation = useUpdateTeamMember();
  const deleteMutation = useDeleteTeamMember();

  const [isFormOpen, setIsFormOpen] = useState(false);
  const [editingUser, setEditingUser] = useState<PlatformUser | null>(null);
  const [form, setForm] = useState<UserForm>(EMPTY_USER_FORM);
  const [notice, setNotice] = useState("");
  const [query, setQuery] = useState("");
  const [roleFilter, setRoleFilter] = useState<"" | UserRole>("");

  const tenants = useMemo(() => (tenantsData?.data ?? []) as ApiTenant[], [tenantsData]);

  const users = useMemo<PlatformUser[]>(
    () => (data?.data ?? []).map((user) => toUiUser(user)),
    [data],
  );

  useEffect(() => {
    if (!notice) return;
    const timer = setTimeout(() => setNotice(""), 5000);
    return () => clearTimeout(timer);
  }, [notice]);

  const filteredUsers = useMemo(
    () =>
      users.filter((user) => {
        const normalizedQuery = query.toLowerCase();
        const matchesQuery =
          user.fullName.toLowerCase().includes(normalizedQuery) ||
          user.email.toLowerCase().includes(normalizedQuery) ||
          user.phone.replace(/\s/g, "").includes(normalizedQuery.replace(/\s/g, ""));
        return matchesQuery && (!roleFilter || user.role === roleFilter);
      }),
    [users, query, roleFilter],
  );

  const openCreateForm = () => {
    setEditingUser(null);
    setForm({ ...EMPTY_USER_FORM });
    setIsFormOpen(true);
  };

  const openEditForm = (user: PlatformUser) => {
    setEditingUser(user);
    setForm(userToForm(user));
    setIsFormOpen(true);
  };

  const submitUser = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    try {
      if (editingUser) {
        await updateMutation.execute(editingUser.id, toApiUserPayload(form, true));
        setNotice(`${form.prenom} ${form.nom} a été modifié avec succès.`);
      } else {
        await createMutation.execute(toApiUserPayload(form, false));
        setNotice(`${form.prenom} ${form.nom} a été ajouté aux utilisateurs.`);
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

  const deactivateUser = async (user: PlatformUser) => {
    if (!window.confirm(`Désactiver le compte de ${user.fullName} ?`)) return;
    try {
      await deleteMutation.execute(user.id);
      setNotice(`Le compte de ${user.fullName} a été désactivé.`);
      void refetch();
    } catch (error) {
      setNotice(
        error instanceof Error
          ? error.message
          : "Une erreur est survenue lors de la désactivation.",
      );
    }
  };

  const isLoading =
    status === "pending" ||
    createMutation.status === "pending" ||
    updateMutation.status === "pending" ||
    deleteMutation.status === "pending";

  const inputClass =
    "rounded-lg border border-outline-variant bg-surface-container-low px-sm py-sm text-body-md text-on-surface outline-none focus:border-primary focus:ring-2 focus:ring-primary/20";

  return (
    <AdminLayout allowedRoles={["super_admin"]}>
      <div className="flex flex-col w-full">
        <div className="px-xl py-lg flex flex-col gap-lg">
          <div className="flex justify-between items-end mb-sm">
            <div className="flex flex-col gap-xs">
              <h1 className="font-display-lg text-display-lg text-on-background m-0 p-0 leading-none">
                Utilisateurs
              </h1>
              <p className="font-body-lg text-body-lg text-on-surface-variant m-0 p-0 max-w-2xl">
                Gestion des comptes de la plateforme : entreprises rattachées, identifiants de
                connexion et rôles.
              </p>
            </div>
            <button
              className="bg-primary text-on-primary hover:bg-primary-container hover:text-on-primary-container px-md py-sm rounded-full font-label-md text-label-md flex items-center gap-xs transition-colors shadow-sm hover:shadow-md h-fit"
              onClick={openCreateForm}
              type="button"
            >
              <UserPlus className="size-5" />
              Ajouter un utilisateur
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

          <div className="bg-surface-container-lowest rounded-xl shadow-[0_4px_20px_rgba(0,0,0,0.02)] flex flex-col">
            <div className="p-md flex flex-col md:flex-row justify-between items-center gap-md border-b border-surface-container-highest">
              <div className="relative w-full md:w-96 group">
                <Search className="absolute left-3 top-1/2 -translate-y-1/2 text-on-surface-variant group-focus-within:text-primary transition-colors size-5" />
                <input
                  aria-label="Rechercher un utilisateur"
                  className="w-full bg-surface-container-low text-on-surface font-body-md text-body-md pl-10 pr-sm py-sm rounded-lg focus:outline-none focus:ring-2 focus:ring-primary/20 transition-all border border-transparent focus:border-primary/50"
                  placeholder="Rechercher un utilisateur..."
                  value={query}
                  onChange={(event) => setQuery(event.target.value)}
                  type="text"
                />
              </div>
              <div className="flex gap-sm w-full md:w-auto">
                <select
                  aria-label="Filtrer les utilisateurs par rôle"
                  className="bg-surface-container-high text-on-surface px-sm py-xs rounded-lg font-label-md text-label-md outline-none"
                  value={roleFilter}
                  onChange={(event) => setRoleFilter(event.target.value as "" | UserRole)}
                >
                  <option value="">Tous les rôles</option>
                  <option value="super_admin">Super admin</option>
                  <option value="tenant_admin">Admin entreprise</option>
                  <option value="employee">Employé</option>
                </select>
              </div>
            </div>
            <div className="overflow-x-auto">
              {isLoading ? (
                <div className="p-xl text-center text-body-md text-on-surface-variant">
                  Chargement des utilisateurs…
                </div>
              ) : filteredUsers.length === 0 ? (
                <div className="p-xl text-center text-body-md text-on-surface-variant">
                  Aucun utilisateur.
                </div>
              ) : (
                <table className="w-full text-left border-collapse">
                  <thead>
                    <tr className="bg-surface-container/50">
                      <th className="px-md py-sm font-label-md text-label-md text-on-surface-variant w-1/4">
                        Utilisateur
                      </th>
                      <th className="px-md py-sm font-label-md text-label-md text-on-surface-variant">
                        Rôle
                      </th>
                      <th className="px-md py-sm font-label-md text-label-md text-on-surface-variant">
                        Entreprise
                      </th>
                      <th className="px-md py-sm font-label-md text-label-md text-on-surface-variant">
                        Identifiants
                      </th>
                      <th className="px-md py-sm font-label-md text-label-md text-on-surface-variant">
                        Statut
                      </th>
                      <th className="px-md py-sm font-label-md text-label-md text-on-surface-variant">
                        Dernière connexion
                      </th>
                      <th className="px-md py-sm font-label-md text-label-md text-on-surface-variant w-24"></th>
                    </tr>
                  </thead>
                  <tbody className="font-body-md text-body-md">
                    {filteredUsers.map((user) => (
                      <tr
                        className={`border-b border-surface-container-highest hover:bg-tertiary-fixed/20 transition-colors group ${
                          user.status === "inactive" ? "bg-error-container/10" : ""
                        }`}
                        key={user.id}
                      >
                        <td className="px-md py-sm">
                          <div className="flex items-center gap-sm">
                            <div className="w-10 h-10 rounded bg-primary-container text-on-primary-container flex items-center justify-center font-headline-md text-headline-md shrink-0">
                              {user.fullName.charAt(0).toUpperCase()}
                            </div>
                            <div className="min-w-0">
                              <p className="font-headline-md text-body-md text-on-surface truncate m-0">
                                {user.fullName}
                              </p>
                              <p className="font-caption text-caption text-on-surface-variant truncate m-0">
                                {user.email || "-"}
                              </p>
                            </div>
                          </div>
                        </td>
                        <td className="px-md py-sm">
                          <span className="inline-flex items-center gap-1 px-2 py-1 rounded-full font-caption text-caption bg-surface-variant text-on-surface-variant">
                            {roleLabels[user.role]}
                          </span>
                        </td>
                        <td className="px-md py-sm text-on-surface">
                          {user.tenantName ? (
                            user.tenantName
                          ) : user.role === "super_admin" ? (
                            <span className="italic text-on-surface-variant">Plateforme</span>
                          ) : (
                            "—"
                          )}
                        </td>
                        <td className="px-md py-sm">
                          <p className="text-on-surface font-variant-numeric tabular-nums m-0">
                            {user.phone || "-"}
                          </p>
                          <p className="font-caption text-caption text-on-surface-variant m-0">
                            {user.email || "-"}
                          </p>
                        </td>
                        <td className="px-md py-sm">
                          <span
                            className={`inline-flex items-center gap-1 px-2 py-1 rounded-full font-caption text-caption ${
                              user.status === "active"
                                ? "bg-secondary-fixed text-on-secondary-fixed"
                                : user.status === "inactive"
                                  ? "bg-error-container text-on-error-container"
                                  : "bg-surface-variant text-on-surface-variant"
                            }`}
                          >
                            <span
                              className={`w-1.5 h-1.5 rounded-full ${
                                user.status === "active"
                                  ? "bg-secondary"
                                  : user.status === "inactive"
                                    ? "bg-error"
                                    : "bg-outline"
                              }`}
                            ></span>
                            {statusLabels[user.status]}
                          </span>
                        </td>
                        <td className="px-md py-sm text-on-surface-variant font-variant-numeric tabular-nums">
                          {formatLastLogin(user.lastLoginAt)}
                        </td>
                        <td className="px-md py-sm text-right">
                          <div className="flex items-center justify-end gap-xs">
                            <button
                              aria-label="Modifier l'utilisateur"
                              className="text-on-surface-variant hover:text-primary transition-colors opacity-0 group-hover:opacity-100 p-1 rounded hover:bg-surface-container"
                              onClick={() => openEditForm(user)}
                              title="Modifier l'utilisateur"
                              type="button"
                            >
                              <Pencil className="size-4" />
                            </button>
                            <button
                              aria-label="Désactiver le compte"
                              className="text-on-surface-variant hover:text-error transition-colors opacity-0 group-hover:opacity-100 p-1 rounded hover:bg-error-container"
                              onClick={() => void deactivateUser(user)}
                              title="Désactiver le compte"
                              type="button"
                            >
                              <Trash2 className="size-4" />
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
                Affichage de {filteredUsers.length} sur {users.length} utilisateurs
              </p>
              <div className="flex items-center gap-xs text-on-surface-variant">
                <Users className="size-4" />
                <span className="font-caption text-caption">
                  {users.filter((user) => user.status === "active").length} comptes actifs
                </span>
              </div>
            </div>
          </div>
        </div>
      </div>

      {isFormOpen && (
        <div className="fixed inset-0 z-[60] flex items-center justify-center bg-on-surface/40 px-md py-lg">
          <form
            className="max-h-full w-full max-w-2xl overflow-y-auto rounded-2xl bg-surface p-lg shadow-2xl"
            onSubmit={submitUser}
          >
            <div className="mb-lg flex items-start justify-between gap-md">
              <div>
                <h2 className="font-headline-lg text-headline-lg text-on-surface">
                  {editingUser ? "Modifier un utilisateur" : "Ajouter un utilisateur"}
                </h2>
                <p className="font-body-md text-body-md text-on-surface-variant">
                  Renseignez les identifiants de connexion, le rôle et l'entreprise rattachée.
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
                <span className="font-label-md text-label-md text-on-surface">Prénom</span>
                <input
                  className={inputClass}
                  minLength={2}
                  placeholder="ex. Amina"
                  required
                  type="text"
                  value={form.prenom}
                  onChange={(event) => setForm({ ...form, prenom: event.target.value })}
                />
              </label>
              <label className="flex flex-col gap-xs">
                <span className="font-label-md text-label-md text-on-surface">Nom</span>
                <input
                  className={inputClass}
                  minLength={2}
                  placeholder="ex. Abdallah"
                  required
                  type="text"
                  value={form.nom}
                  onChange={(event) => setForm({ ...form, nom: event.target.value })}
                />
              </label>
              <label className="flex flex-col gap-xs">
                <span className="font-label-md text-label-md text-on-surface">Email</span>
                <input
                  className={inputClass}
                  placeholder="ex. amina@entreprise.fr"
                  required
                  type="email"
                  value={form.email}
                  onChange={(event) => setForm({ ...form, email: event.target.value })}
                />
              </label>
              <label className="flex flex-col gap-xs">
                <span className="font-label-md text-label-md text-on-surface">Téléphone</span>
                <input
                  className={inputClass}
                  minLength={3}
                  pattern="[+0-9][0-9 ]*"
                  placeholder="+262 639 00 00 00"
                  required
                  type="tel"
                  value={form.telephone}
                  onChange={(event) => setForm({ ...form, telephone: event.target.value })}
                />
              </label>
              <label className="flex flex-col gap-xs">
                <span className="font-label-md text-label-md text-on-surface">Rôle</span>
                <select
                  className={inputClass}
                  required
                  value={form.role}
                  onChange={(event) =>
                    setForm({ ...form, role: event.target.value as UserForm["role"] })
                  }
                >
                  <option value="">Sélectionner un rôle</option>
                  <option value="super_admin">Super admin</option>
                  <option value="tenant_admin">Admin entreprise</option>
                  <option value="employee">Employé</option>
                </select>
              </label>
              {form.role !== "super_admin" && (
                <label className="flex flex-col gap-xs">
                  <span className="font-label-md text-label-md text-on-surface">Entreprise</span>
                  <select
                    className={inputClass}
                    required
                    value={form.entrepriseId}
                    onChange={(event) => setForm({ ...form, entrepriseId: event.target.value })}
                  >
                    <option value="">Sélectionner une entreprise</option>
                    {tenants.map((tenant) => (
                      <option key={tenant.id} value={tenant.id}>
                        {tenant.name}
                      </option>
                    ))}
                  </select>
                </label>
              )}
              <label className="flex flex-col gap-xs">
                <span className="font-label-md text-label-md text-on-surface">Mot de passe</span>
                <input
                  className={inputClass}
                  minLength={8}
                  placeholder={
                    editingUser
                      ? "Laisser vide pour ne pas modifier"
                      : "Laisser vide pour une invitation sans mot de passe"
                  }
                  type="password"
                  value={form.motDePasse}
                  onChange={(event) => setForm({ ...form, motDePasse: event.target.value })}
                />
              </label>
              {editingUser && (
                <label className="flex flex-col gap-xs">
                  <span className="font-label-md text-label-md text-on-surface">Statut</span>
                  <select
                    className={inputClass}
                    value={form.statut}
                    onChange={(event) =>
                      setForm({
                        ...form,
                        statut: event.target.value as UserForm["statut"],
                      })
                    }
                  >
                    <option value="active">Actif</option>
                    <option value="inactive">Inactif</option>
                  </select>
                </label>
              )}
              <label className="flex items-center gap-sm md:col-span-2">
                <input
                  checked={form.exigerChangementMotDePasse}
                  className="size-4 accent-primary"
                  type="checkbox"
                  onChange={(event) =>
                    setForm({
                      ...form,
                      exigerChangementMotDePasse: event.target.checked,
                    })
                  }
                />
                <span className="font-body-md text-body-md text-on-surface">
                  Exiger un changement de mot de passe à la prochaine connexion
                </span>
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
                {editingUser ? "Enregistrer les modifications" : "Créer l'utilisateur"}
              </button>
            </div>
          </form>
        </div>
      )}
    </AdminLayout>
  );
}

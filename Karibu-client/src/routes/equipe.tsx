import { createFileRoute } from "@tanstack/react-router";
import { useEffect, useState, type FormEvent } from "react";
import { Pencil, Trash2, UserPlus, X } from "lucide-react";
import { AdminLayout } from "@/components/AdminLayout";
import { useSafeTeamMembers } from "@/api/hooks/safe-hooks";
import { useCreateTeamMember, useUpdateTeamMember } from "@/api/hooks/mutations";
import type { TeamUser } from "@/api/types";

type UiTeamMember = {
  id: string;
  prenom: string;
  nom: string;
  telephone: string;
  email: string;
  role: string;
  status: "actif" | "inactif";
};

function toUiTeamMember(apiUser: TeamUser): UiTeamMember {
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
  const [prenom, ...rest] = fullName.split(" ");
  const nom = rest.join(" ");
  const phone = typeof raw["phone"] === "string" ? raw["phone"] : "";
  const rawStatus = String(raw["status"] ?? "").toLowerCase();
  const status: UiTeamMember["status"] =
    rawStatus === "actif" || rawStatus === "active"
      ? "actif"
      : rawStatus === "inactif" || rawStatus === "inactive"
        ? "inactif"
        : "inactif";
  return {
    id: raw.id,
    prenom: prenom ?? "",
    nom,
    telephone: phone,
    email: typeof raw.email === "string" ? raw.email : "",
    role: typeof raw.role === "string" ? raw.role : "tenant_admin",
    status,
  };
}

export const Route = createFileRoute("/equipe")({
  component: Equipe,
  head: () => ({
    meta: [
      { title: "Équipe de gestion — Karibu Dagoni" },
      { name: "description", content: "Gestion des administrateurs de l'entreprise courante." },
    ],
  }),
});

function Equipe() {
  const { data, status, isUsingFallback } = useSafeTeamMembers({ page: 1, per_page: 50 });
  const { execute: createTeamMember, status: createStatus } = useCreateTeamMember();
  const { execute: updateTeamMember, status: updateStatus } = useUpdateTeamMember();

  const [members, setMembers] = useState<UiTeamMember[]>([]);
  const [isOpen, setIsOpen] = useState(false);
  const [editing, setEditing] = useState<UiTeamMember | null>(null);
  const [form, setForm] = useState({ prenom: "", nom: "", telephone: "", email: "" });
  const [query, setQuery] = useState("");
  const [statusFilter, setStatusFilter] = useState<"" | UiTeamMember["status"]>("");
  const [notice, setNotice] = useState("");

  useEffect(() => {
    if (data?.data) {
      setMembers(data.data.map(toUiTeamMember).filter((member) => member.role === "tenant_admin"));
    }
  }, [data]);

  const isLoading =
    status === "pending" || createStatus === "pending" || updateStatus === "pending";

  const openForm = (member?: UiTeamMember) => {
    setEditing(member ?? null);
    setForm(
      member
        ? {
            prenom: member.prenom,
            nom: member.nom,
            telephone: member.telephone,
            email: member.email,
          }
        : { prenom: "", nom: "", telephone: "", email: "" },
    );
    setIsOpen(true);
  };

  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (!/^\+?[0-9 ]{8,17}$/.test(form.telephone.trim())) {
      setNotice(
        "Le téléphone doit contenir 8 à 15 chiffres (espaces acceptés), avec un + optionnel.",
      );
      return;
    }

    const basePayload = {
      first_name: form.prenom.trim(),
      last_name: form.nom.trim(),
      email: form.email.trim(),
      phone: form.telephone.trim(),
      role: "tenant_admin",
    };
    // Création sans mot de passe : la première connexion se fait par code OTP
    // (le backend ne l'envoie qu'aux comptes actifs). Jamais de `status` en
    // modification : ne pas réactiver un compte désactivé.
    const payload = editing ? basePayload : { ...basePayload, status: "active" };

    try {
      if (editing) {
        await updateTeamMember(editing.id, payload);
        const updated: UiTeamMember = {
          ...editing,
          prenom: form.prenom.trim(),
          nom: form.nom.trim(),
          telephone: form.telephone.trim(),
          email: form.email.trim(),
          role: "tenant_admin",
        };
        setMembers((prev) => prev.map((item) => (item.id === editing.id ? updated : item)));
        setNotice(`${form.prenom} ${form.nom} a été modifié.`);
      } else {
        const result = await createTeamMember(payload);
        const id =
          result && typeof result === "object" && "id" in result && typeof result.id === "string"
            ? result.id
            : `local-${Date.now()}`;
        const created: UiTeamMember = {
          id,
          prenom: form.prenom.trim(),
          nom: form.nom.trim(),
          telephone: form.telephone.trim(),
          email: form.email.trim(),
          role: "tenant_admin",
          status: "actif",
        };
        setMembers((prev) => [...prev, created]);
        setNotice(
          `${form.prenom} ${form.nom} a été ajouté comme administrateur. Un compte sans mot de passe a été créé : la première connexion se fait par code reçu par e-mail ou SMS.`,
        );
      }
      setIsOpen(false);
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      setNotice(`Erreur lors de l'enregistrement : ${message}`);
    }
  };

  const filteredMembers = members
    .filter((member) =>
      `${member.prenom} ${member.nom} ${member.email} ${member.telephone}`
        .toLowerCase()
        .includes(query.toLowerCase()),
    )
    .filter((member) => !statusFilter || member.status === statusFilter);

  return (
    <AdminLayout allowedRoles={["tenant_admin"]}>
      <div className="min-h-screen px-lg py-xl">
        <div className="mx-auto flex max-w-container-max flex-col gap-lg">
          <header className="flex flex-col justify-between gap-md md:flex-row md:items-end">
            <div>
              <h1 className="font-display-lg text-display-lg text-primary">Équipe de gestion</h1>
              <p className="mt-xs font-body-lg text-on-surface-variant">
                Gérez les administrateurs de l'entreprise courante. Les comptes sont créés sans mot
                de passe : la première connexion se fait par code reçu par e-mail ou SMS, puis la
                personne définit son propre mot de passe.
              </p>
            </div>
            <button
              className="flex items-center gap-xs rounded-full bg-primary px-lg py-sm text-on-primary"
              onClick={() => openForm()}
              type="button"
            >
              <UserPlus className="size-5" />
              Ajouter un administrateur
            </button>
          </header>

          {isUsingFallback && (
            <div className="rounded-lg bg-tertiary-container px-md py-sm text-on-tertiary-container">
              Mode hors ligne : données de démonstration affichées.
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
                aria-label="Rechercher un administrateur"
                className="flex-1 rounded-lg bg-surface-container-low px-md py-sm outline-none focus:ring-2 focus:ring-primary/20"
                placeholder="Rechercher un administrateur..."
                value={query}
                onChange={(event) => setQuery(event.target.value)}
              />
              <select
                aria-label="Filtrer les administrateurs par statut"
                className="rounded-lg bg-surface-container-low px-md py-sm outline-none focus:ring-2 focus:ring-primary/20"
                value={statusFilter}
                onChange={(event) =>
                  setStatusFilter(event.target.value as "" | UiTeamMember["status"])
                }
              >
                <option value="">Tous les statuts</option>
                <option value="actif">Actifs</option>
                <option value="inactif">Inactifs</option>
              </select>
            </div>

            {isLoading && members.length === 0 ? (
              <div className="p-xl text-center text-on-surface-variant">
                Chargement de l'équipe…
              </div>
            ) : (
              <table className="w-full text-left">
                <thead className="bg-surface-container-low">
                  <tr>
                    {["Administrateur", "Téléphone", "Email", "Rôle", "Statut", ""].map(
                      (heading) => (
                        <th
                          className="px-md py-sm font-label-md text-on-surface-variant"
                          key={heading}
                        >
                          {heading}
                        </th>
                      ),
                    )}
                  </tr>
                </thead>
                <tbody>
                  {filteredMembers.map((member) => (
                    <tr className="border-t border-outline-variant/20" key={member.id}>
                      <td className="px-md py-md font-headline-md text-on-surface">
                        {member.prenom} {member.nom}
                      </td>
                      <td className="px-md py-md text-on-surface-variant">{member.telephone}</td>
                      <td className="px-md py-md text-on-surface-variant">
                        {member.email || "Non renseigné"}
                      </td>
                      <td className="px-md py-md text-on-surface-variant">Administrateur</td>
                      <td className="px-md py-md">
                        <span className="rounded-full bg-secondary-fixed/40 px-sm py-xs text-caption">
                          {member.status === "actif" ? "Actif" : "Inactif"}
                        </span>
                      </td>
                      <td className="whitespace-nowrap px-md py-md text-right">
                        <button
                          aria-label="Modifier l'administrateur"
                          className="rounded-full p-xs text-on-surface-variant hover:bg-surface-container-high hover:text-primary"
                          onClick={() => openForm(member)}
                          title="Modifier"
                          type="button"
                        >
                          <Pencil className="size-5" />
                        </button>
                        <button
                          aria-label="Supprimer l'administrateur"
                          className="rounded-full p-xs text-error hover:bg-error-container"
                          onClick={() =>
                            setMembers((prev) => prev.filter((item) => item.id !== member.id))
                          }
                          title="Supprimer"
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
        <div className="fixed inset-0 z-[60] flex items-center justify-center bg-on-surface/40 px-md">
          <form
            className="w-full max-w-lg rounded-2xl bg-surface p-lg shadow-2xl"
            onSubmit={submit}
          >
            <div className="mb-lg flex justify-between">
              <div>
                <h2 className="font-headline-lg text-headline-lg text-on-surface">
                  {editing ? "Modifier l'administrateur" : "Ajouter un administrateur"}
                </h2>
                <p className="font-body-md text-on-surface-variant">
                  Le compte est créé sans mot de passe : la première connexion se fait par code reçu
                  par e-mail ou SMS, puis la personne définit son propre mot de passe.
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
                <span>Prénom</span>
                <input
                  className="rounded-lg border border-outline-variant bg-surface-container-low p-sm"
                  maxLength={120}
                  placeholder="ex. Zainaba"
                  required
                  value={form.prenom}
                  onChange={(event) => setForm({ ...form, prenom: event.target.value })}
                />
              </label>
              <label className="flex flex-col gap-xs">
                <span>Nom</span>
                <input
                  className="rounded-lg border border-outline-variant bg-surface-container-low p-sm"
                  maxLength={120}
                  placeholder="ex. Saïd"
                  required
                  value={form.nom}
                  onChange={(event) => setForm({ ...form, nom: event.target.value })}
                />
              </label>
              <label className="flex flex-col gap-xs">
                <span>Téléphone</span>
                <input
                  className="rounded-lg border border-outline-variant bg-surface-container-low p-sm"
                  pattern="^\+?[0-9 ]{8,17}$"
                  placeholder="+262639000000"
                  required
                  value={form.telephone}
                  onChange={(event) => setForm({ ...form, telephone: event.target.value })}
                />
              </label>
              <label className="flex flex-col gap-xs">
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
            <div className="mt-lg flex justify-end gap-sm">
              <button
                className="rounded-full px-md py-sm"
                onClick={() => setIsOpen(false)}
                type="button"
              >
                Annuler
              </button>
              <button
                className="rounded-full bg-primary px-lg py-sm text-on-primary disabled:opacity-60"
                disabled={isLoading}
                type="submit"
              >
                {isLoading ? "Enregistrement…" : "Enregistrer"}
              </button>
            </div>
          </form>
        </div>
      )}
    </AdminLayout>
  );
}

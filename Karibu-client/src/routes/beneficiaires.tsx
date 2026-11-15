import { createFileRoute } from "@tanstack/react-router";
import { useEffect, useMemo, useState, type FormEvent } from "react";
import { Pencil, User, UserPlus, UserX, X } from "lucide-react";
import { AdminLayout } from "@/components/AdminLayout";
import { useSafeBeneficiaries } from "@/api/hooks/safe-hooks";
import type { BeneficiaryCreateRequest } from "@/api/types";
import { useCreateBeneficiary, useUpdateBeneficiary } from "@/api/hooks/mutations";
import type { Beneficiary as ApiBeneficiary } from "@/api/types";

type BeneficiaryStatus = "actif" | "inactif";
type UiBeneficiary = {
  id: string;
  nom: string;
  prenom: string;
  telephone: string;
  adresse: string;
  notes: string;
  status: BeneficiaryStatus;
};

const EMPTY_FORM = {
  nom: "",
  prenom: "",
  telephone: "",
  adresse: "",
  notes: "",
};

function toUiBeneficiary(api: ApiBeneficiary): UiBeneficiary {
  const raw = api as ApiBeneficiary & Record<string, unknown>;
  // L'API renvoie first_name/last_name (le champ name n'existe pas).
  const prenom = typeof raw["first_name"] === "string" ? raw["first_name"].trim() : "";
  const nom = typeof raw["last_name"] === "string" ? raw["last_name"].trim() : "";
  const rawStatus = String(raw["status"] ?? "").toLowerCase();
  const status: BeneficiaryStatus =
    rawStatus === "active" || rawStatus === "actif" ? "actif" : "inactif";

  return {
    id: api.id,
    nom,
    prenom,
    telephone: ((api["phone"] as string | undefined) ?? "").replace(/[^\d+ ]/g, "").trim(),
    adresse: ((api["address"] as string | undefined) ?? "").trim(),
    notes: ((api["notes"] as string | undefined) ?? "").trim(),
    status,
  };
}

export const Route = createFileRoute("/beneficiaires")({
  component: Beneficiaires,
  head: () => ({
    meta: [
      { title: "Bénéficiaires — Karibu Dagoni" },
      {
        name: "description",
        content: "Gestion des dossiers et besoins des personnes accompagnées.",
      },
    ],
  }),
});

function Beneficiaires() {
  const { data, status, isUsingFallback, execute } = useSafeBeneficiaries({
    page: 1,
    per_page: 50,
  });
  const createMutation = useCreateBeneficiary();
  const updateMutation = useUpdateBeneficiary();

  const [query, setQuery] = useState("");
  const [statusFilter, setStatusFilter] = useState<"" | BeneficiaryStatus>("");
  const [isOpen, setIsOpen] = useState(false);
  const [editing, setEditing] = useState<UiBeneficiary | null>(null);
  const [form, setForm] = useState(EMPTY_FORM);
  const [notice, setNotice] = useState("");

  const apiItems = useMemo<UiBeneficiary[]>(() => {
    if (!data) return [];
    return (data.data ?? []).map(toUiBeneficiary);
  }, [data]);

  useEffect(() => {
    if (!notice) return;
    const timer = setTimeout(() => setNotice(""), 5000);
    return () => clearTimeout(timer);
  }, [notice]);

  const openForm = (item?: UiBeneficiary) => {
    setEditing(item ?? null);
    setForm(
      item
        ? {
            nom: item.nom,
            prenom: item.prenom,
            telephone: item.telephone,
            adresse: item.adresse,
            notes: item.notes,
          }
        : EMPTY_FORM,
    );
    setIsOpen(true);
  };

  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();

    const nom = form.nom.trim();
    const prenom = form.prenom.trim();
    const telephone = form.telephone.replace(/[^\d+ ]/g, "").trim();
    const adresse = form.adresse.trim();
    const notes = form.notes.trim();
    const payload: BeneficiaryCreateRequest = {
      first_name: prenom,
      last_name: nom,
      phone: telephone || undefined,
      address: adresse || undefined,
      notes: notes || undefined,
    };

    try {
      if (editing) {
        await updateMutation.execute(editing.id, payload);
      } else {
        await createMutation.execute(payload);
      }

      await execute();
      setNotice(`${prenom} ${nom} a été ${editing ? "modifié" : "ajouté"}.`);
      setIsOpen(false);
    } catch {
      setNotice(`Erreur lors de ${editing ? "la modification" : "l'ajout"}. Veuillez réessayer.`);
    }
  };

  const toggleStatus = async (item: UiBeneficiary, nextStatus: BeneficiaryStatus) => {
    try {
      await updateMutation.execute(item.id, {
        status: nextStatus === "actif" ? "active" : "inactive",
      });
      await execute();
      setNotice(
        `${item.prenom} ${item.nom} est maintenant ${nextStatus === "actif" ? "actif" : "inactif"}.`,
      );
    } catch {
      setNotice("Erreur lors du changement de statut. Veuillez réessayer.");
    }
  };

  const filteredItems = apiItems.filter((item) => {
    const matchesQuery = `${item.nom} ${item.prenom} ${item.telephone}`
      .toLowerCase()
      .includes(query.toLowerCase());
    const matchesStatus = !statusFilter || item.status === statusFilter;
    return matchesQuery && matchesStatus;
  });

  const isLoading =
    status === "pending" ||
    createMutation.status === "pending" ||
    updateMutation.status === "pending";

  return (
    <AdminLayout allowedRoles={["tenant_admin"]}>
      <div className="min-h-screen px-lg py-xl">
        <div className="mx-auto flex max-w-container-max flex-col gap-lg">
          <header className="flex flex-col justify-between gap-md md:flex-row md:items-end">
            <div>
              <h1 className="font-display-lg text-display-lg text-primary">Bénéficiaires</h1>
              <p className="mt-xs max-w-2xl font-body-lg text-on-surface-variant">
                Gérez les dossiers, coordonnées et besoins des personnes accompagnées.
              </p>
            </div>
            <button
              className="flex items-center gap-xs rounded-full bg-primary px-lg py-sm text-on-primary"
              onClick={() => openForm()}
              type="button"
            >
              <UserPlus className="size-5" />
              Ajouter un bénéficiaire
            </button>
          </header>

          {isUsingFallback && (
            <div className="rounded-lg bg-tertiary-fixed/30 px-md py-sm text-on-surface">
              Mode démo : les données affichées sont locales (fallback API).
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
                aria-label="Rechercher un bénéficiaire"
                className="flex-1 rounded-lg bg-surface-container-low px-md py-sm outline-none focus:ring-2 focus:ring-primary/20"
                placeholder="Rechercher un bénéficiaire..."
                value={query}
                onChange={(event) => setQuery(event.target.value)}
              />
              <select
                aria-label="Filtrer les bénéficiaires par statut"
                className="rounded-lg bg-surface-container-low px-md py-sm outline-none focus:ring-2 focus:ring-primary/20"
                value={statusFilter}
                onChange={(event) => setStatusFilter(event.target.value as "" | BeneficiaryStatus)}
              >
                <option value="">Tous les statuts</option>
                <option value="actif">Actifs</option>
                <option value="inactif">Inactifs</option>
              </select>
            </div>

            {status === "pending" && (
              <div className="p-lg text-center text-on-surface-variant">
                Chargement des bénéficiaires…
              </div>
            )}

            {status !== "pending" && (
              <table className="w-full text-left">
                <thead className="bg-surface-container-low">
                  <tr>
                    {["Bénéficiaire", "Téléphone", "Adresse", "Statut", ""].map((heading) => (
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
                  {filteredItems.map((item) => (
                    <tr className="border-t border-outline-variant/20" key={item.id}>
                      <td className="px-md py-md font-headline-md text-on-surface">
                        {item.prenom} {item.nom}
                      </td>
                      <td className="px-md py-md text-on-surface-variant">
                        {item.telephone || "Non renseigné"}
                      </td>
                      <td className="px-md py-md text-on-surface-variant">
                        {item.adresse || "Non renseignée"}
                      </td>
                      <td className="px-md py-md">
                        <span
                          className={`rounded-full px-sm py-xs text-caption ${
                            item.status === "actif"
                              ? "bg-secondary-fixed/40 text-on-secondary-fixed"
                              : "bg-surface-container-high text-on-surface-variant"
                          }`}
                        >
                          {item.status === "actif" ? "Actif" : "Inactif"}
                        </span>
                      </td>
                      <td className="whitespace-nowrap px-md py-md text-right">
                        <button
                          aria-label="Modifier"
                          className="rounded-full p-xs text-on-surface-variant hover:bg-surface-container-high hover:text-primary"
                          onClick={() => openForm(item)}
                          title="Modifier"
                          type="button"
                        >
                          <Pencil className="size-5" />
                        </button>
                        <button
                          aria-label="Désactiver"
                          className="rounded-full p-xs text-on-surface-variant hover:bg-error-container hover:text-error"
                          onClick={() => toggleStatus(item, "inactif")}
                          title="Désactiver"
                          type="button"
                        >
                          <UserX className="size-5" />
                        </button>
                        {item.status === "inactif" && (
                          <button
                            aria-label="Réactiver"
                            className="rounded-full p-xs text-secondary hover:bg-secondary-fixed/40"
                            onClick={() => toggleStatus(item, "actif")}
                            title="Réactiver"
                            type="button"
                          >
                            <User className="size-5" />
                          </button>
                        )}
                      </td>
                    </tr>
                  ))}

                  {filteredItems.length === 0 && (
                    <tr>
                      <td className="px-md py-lg text-center text-on-surface-variant" colSpan={5}>
                        Aucun bénéficiaire trouvé.
                      </td>
                    </tr>
                  )}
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
                  {editing ? "Modifier le bénéficiaire" : "Ajouter un bénéficiaire"}
                </h2>
                <p className="font-body-md text-on-surface-variant">
                  Le statut est géré par les actions Activer et Désactiver.
                </p>
              </div>
              <button aria-label="Fermer" onClick={() => setIsOpen(false)} type="button">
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
                  maxLength={30}
                  placeholder="0639 XX XX XX"
                  value={form.telephone}
                  onChange={(event) => setForm({ ...form, telephone: event.target.value })}
                />
              </label>
              <label className="flex flex-col gap-xs">
                <span>Adresse</span>
                <input
                  className="rounded-lg border border-outline-variant bg-surface-container-low p-sm"
                  maxLength={240}
                  placeholder="12 rue des Bougainvilliers, 97600 Mamoudzou"
                  value={form.adresse}
                  onChange={(event) => setForm({ ...form, adresse: event.target.value })}
                />
              </label>
              <label className="flex flex-col gap-xs md:col-span-2">
                <span>Notes</span>
                <textarea
                  className="min-h-28 rounded-lg border border-outline-variant bg-surface-container-low p-sm"
                  maxLength={2000}
                  placeholder="Besoins spécifiques, consignes ou informations utiles..."
                  value={form.notes}
                  onChange={(event) => setForm({ ...form, notes: event.target.value })}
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
                className="rounded-full bg-primary px-lg py-sm text-on-primary disabled:opacity-50"
                disabled={isLoading}
                type="submit"
              >
                Enregistrer
              </button>
            </div>
          </form>
        </div>
      )}
    </AdminLayout>
  );
}

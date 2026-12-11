import { createFileRoute } from "@tanstack/react-router";
import { useEffect, useMemo, useState, type FormEvent } from "react";
import { ChevronLeft, ChevronRight, Download, X } from "lucide-react";
import { AdminLayout } from "@/components/AdminLayout";
import { useSafeBeneficiaries, useSafePointages, useSafeTeamMembers } from "@/api/hooks/safe-hooks";
import { useResolvePointageAnomaly } from "@/api/hooks/mutations";
import { useKaribuApi } from "@/api/react-provider";
import { userMessageForError } from "@/api/utils/errors";
import type { Pointage as ApiPointage, PointageAnomaly as ApiPointageAnomaly } from "@/api/types";

type Status = "termine" | "enCours" | "anomalie" | "nonCommence";
type UiPointage = {
  id: string;
  employeId?: string | undefined;
  employeNom: string;
  beneficiaryId?: string | undefined;
  beneficiaryNom?: string | undefined;
  date: string;
  statut: Status;
  localisation?: string | undefined;
  arrivee?:
    | {
        heure?: string | undefined;
        timestamp?: string | undefined;
        localisation?: { lat: number; lng: number; adresse?: string | undefined } | undefined;
        photo?: string | undefined;
        signatureEmploye?: string | undefined;
        signatureBeneficiaire?: string | undefined;
      }
    | undefined;
  depart?:
    | {
        heure?: string | undefined;
        timestamp?: string | undefined;
        localisation?: { lat: number; lng: number; adresse?: string | undefined } | undefined;
        photo?: string | undefined;
        signatureEmploye?: string | undefined;
        signatureBeneficiaire?: string | undefined;
      }
    | undefined;
  duree?: string | undefined;
  anomalies?:
    | {
        id?: string | undefined;
        type: string;
        message?: string | undefined;
        status?: string | undefined;
        resolutionNote?: string | undefined;
      }[]
    | undefined;
};

const statusLabels: Record<Status, string> = {
  termine: "Complet",
  enCours: "En cours",
  anomalie: "Anomalie",
  nonCommence: "Non commencé",
};

const apiStatusToUi: Record<string, Status> = {
  completed: "termine",
  in_progress: "enCours",
  anomaly: "anomalie",
  not_started: "nonCommence",
};

const uiStatusToApi: Record<Status, string> = {
  termine: "completed",
  enCours: "in_progress",
  anomalie: "anomaly",
  nonCommence: "not_started",
};

const PER_PAGE = 25;
/** Le serveur plafonne `per_page` à 200 : borne des pages balayées pour le CSV. */
const EXPORT_PER_PAGE = 200;

const anomalyLabels: Record<string, string> = {
  late_arrival: "Retard à l'arrivée",
  missing_signature: "Signature manquante",
  imprecise_geolocation: "Géolocalisation imprécise",
  implausible_geolocation: "GPS incohérent (hors Mayotte)",
  abnormal_duration: "Durée anormale",
  missing_departure: "Départ non pointé",
  overlapping_mission: "Chevauchement de missions",
  closed_period_modification: "Période de paie clôturée modifiée",
};

const anomalyStatusLabels: Record<string, string> = {
  open: "Ouverte",
  resolved: "Résolue",
  dismissed: "Justifiée",
};

const anomalyStatusClasses: Record<string, string> = {
  open: "bg-error-container text-on-error-container",
  resolved: "bg-secondary-fixed/40 text-on-secondary-fixed",
  dismissed: "bg-surface-container-high text-on-surface-variant",
};

const statusClasses: Record<Status, string> = {
  termine: "bg-secondary-fixed/40 text-on-secondary-fixed",
  enCours: "bg-primary-fixed text-on-primary-fixed",
  anomalie: "bg-error-container text-on-error-container",
  nonCommence: "bg-surface-container-high text-on-surface-variant",
};

function toTimeString(value: unknown): string | undefined {
  if (typeof value !== "string" || value.length === 0) return undefined;
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) {
    // Fallback: assume value is already "HH:MM" or similar
    return value.slice(0, 5);
  }
  return date.toLocaleTimeString("fr-FR", { hour: "2-digit", minute: "2-digit" });
}

function toDateString(value: unknown): string | undefined {
  if (typeof value !== "string" || value.length === 0) return undefined;
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return undefined;
  return date.toISOString().split("T")[0];
}

function formatDuration(minutes: number): string {
  const hours = Math.floor(minutes / 60);
  const mins = Math.round(minutes % 60);
  if (hours === 0) return `${mins} min`;
  return mins === 0 ? `${hours} h` : `${hours} h ${mins.toString().padStart(2, "0")}`;
}

function toLocation(
  value: unknown,
): { lat: number; lng: number; adresse?: string | undefined } | undefined {
  if (typeof value !== "object" || value === null) return undefined;
  const loc = value as Record<string, unknown>;
  const lat = typeof loc["lat"] === "number" ? loc["lat"] : Number(loc["lat"]);
  const lng = typeof loc["lng"] === "number" ? loc["lng"] : Number(loc["lng"]);
  if (Number.isNaN(lat) || Number.isNaN(lng)) return undefined;
  return {
    lat,
    lng,
    adresse:
      typeof loc["adresse"] === "string"
        ? loc["adresse"]
        : typeof loc["address"] === "string"
          ? loc["address"]
          : undefined,
  };
}

/** L'API porte la position à plat (`arrival_lat`, `arrival_lng`, `arrival_address`). */
function toFlatLocation(
  raw: Record<string, unknown>,
  prefix: "arrival" | "departure",
): { lat: number; lng: number; adresse?: string | undefined } | undefined {
  const lat = raw[`${prefix}_lat`];
  const lng = raw[`${prefix}_lng`];
  if (lat === null || lat === undefined || lng === null || lng === undefined) return undefined;
  const address = raw[`${prefix}_address`];
  return toLocation({
    lat,
    lng,
    adresse: typeof address === "string" ? address : undefined,
  });
}

function beneficiaryName(value: unknown): string | undefined {
  if (typeof value !== "object" || value === null) return undefined;
  const record = value as Record<string, unknown>;
  const name = [record["first_name"], record["last_name"]]
    .filter((part): part is string => typeof part === "string" && part.length > 0)
    .join(" ");
  return name || undefined;
}

function toAnomalies(value: unknown):
  | {
      id?: string | undefined;
      type: string;
      message?: string | undefined;
      status?: string | undefined;
      resolutionNote?: string | undefined;
    }[]
  | undefined {
  if (!Array.isArray(value)) return undefined;
  const anomalies: {
    id?: string | undefined;
    type: string;
    message?: string | undefined;
    status?: string | undefined;
    resolutionNote?: string | undefined;
  }[] = [];
  for (const item of value) {
    if (typeof item !== "object" || item === null) continue;
    const anomaly = item as Record<string, unknown>;
    const type = typeof anomaly["type"] === "string" ? anomaly["type"] : "";
    if (type.length === 0) continue;
    const id = typeof anomaly["id"] === "string" ? anomaly["id"] : undefined;
    const message = typeof anomaly["message"] === "string" ? anomaly["message"] : undefined;
    const status = typeof anomaly["status"] === "string" ? anomaly["status"] : undefined;
    const resolutionNote =
      typeof anomaly["resolution_note"] === "string" ? anomaly["resolution_note"] : undefined;
    anomalies.push({
      ...(id !== undefined ? { id } : {}),
      type,
      ...(message !== undefined ? { message } : {}),
      ...(status !== undefined ? { status } : {}),
      ...(resolutionNote !== undefined ? { resolutionNote } : {}),
    });
  }
  return anomalies.length > 0 ? anomalies : undefined;
}

function getStringField(data: Record<string, unknown>, keys: string[]): string | undefined {
  for (const key of keys) {
    const value = data[key];
    if (typeof value === "string" && value.length > 0) return value;
  }
  return undefined;
}

function toUiPointage(
  apiPointage: ApiPointage,
  beneficiaryNames?: ReadonlyMap<string, string>,
): UiPointage {
  const raw = apiPointage as ApiPointage & Record<string, unknown>;
  const arrival = typeof raw.arrival_time === "string" ? raw.arrival_time : undefined;
  const departure = typeof raw.departure_time === "string" ? raw.departure_time : undefined;

  const apiStatus = typeof raw.status === "string" ? apiStatusToUi[raw.status] : undefined;

  // Le statut fait foi côté serveur ; la déduction sur les horodatages ne
  // sert qu'en repli (données de démonstration sans champ status).
  let statut: Status;
  if (apiStatus) {
    statut = apiStatus;
  } else if (arrival && departure) {
    statut = "termine";
  } else if (arrival && !departure) {
    statut = "enCours";
  } else if (!arrival && departure) {
    statut = "anomalie";
  } else {
    statut = "nonCommence";
  }

  let duree: string | undefined;
  if (typeof raw["duration_minutes"] === "number" && departure) {
    duree = formatDuration(raw["duration_minutes"]);
  } else if (arrival && departure) {
    const arrivalDate = new Date(arrival);
    const departureDate = new Date(departure);
    if (!Number.isNaN(arrivalDate.getTime()) && !Number.isNaN(departureDate.getTime())) {
      const diffMinutes = (departureDate.getTime() - arrivalDate.getTime()) / 1000 / 60;
      if (diffMinutes > 0) duree = formatDuration(diffMinutes);
    }
  }

  const employeNom =
    getStringField(raw, [
      "employee_name",
      "employe_nom",
      "employeNom",
      "user_name",
      "agent_name",
    ]) ?? `Pointage ${raw.id}`;

  return {
    id: raw.id,
    employeId: getStringField(raw, ["employee_id", "employe_id", "user_id", "agent_id"]),
    employeNom,
    beneficiaryId: getStringField(raw, ["beneficiary_id", "beneficiaire_id", "beneficiaryId"]),
    beneficiaryNom:
      getStringField(raw, [
        "beneficiary_name",
        "beneficiaire_nom",
        "beneficiaryNom",
        "beneficiaire",
        "arrival_beneficiary_name",
      ]) ??
      beneficiaryName(raw["beneficiary"]) ??
      beneficiaryNames?.get(getStringField(raw, ["beneficiary_id"]) ?? ""),
    date: raw.date,
    statut,
    localisation:
      getStringField(raw, ["location", "adresse", "address", "site", "localisation"]) ??
      getStringField(raw, ["arrival_address"]) ??
      toLocation(raw["location"])?.adresse,
    arrivee: arrival
      ? {
          heure: toTimeString(arrival),
          timestamp: arrival,
          localisation:
            toLocation(raw["arrival_location"] ?? raw["arrival_localisation"]) ??
            toFlatLocation(raw, "arrival"),
          photo: getStringField(raw, ["arrival_photo", "arrivalPhoto", "photo_arrivee"]),
          signatureEmploye: getStringField(raw, [
            "arrival_employee_signature",
            "arrival_signature",
            "arrivalSignature",
          ]),
          signatureBeneficiaire: getStringField(raw, ["arrival_beneficiary_signature"]),
        }
      : undefined,
    depart: departure
      ? {
          heure: toTimeString(departure),
          timestamp: departure,
          localisation:
            toLocation(raw["departure_location"] ?? raw["departure_localisation"]) ??
            toFlatLocation(raw, "departure"),
          photo: getStringField(raw, ["departure_photo", "departurePhoto", "photo_depart"]),
          signatureEmploye: getStringField(raw, [
            "departure_employee_signature",
            "departure_signature",
            "departureSignature",
          ]),
          signatureBeneficiaire: getStringField(raw, ["departure_beneficiary_signature"]),
        }
      : undefined,
    duree,
    anomalies: toAnomalies(raw["anomalies"]),
  };
}

function applyAnomalyUpdate(pointage: UiPointage, updated: ApiPointageAnomaly): UiPointage {
  const anomalies = (pointage.anomalies ?? []).map((anomaly) =>
    anomaly.id === updated.id
      ? {
          ...anomaly,
          status: updated.status ?? anomaly.status,
          resolutionNote: updated.resolution_note ?? undefined,
        }
      : anomaly,
  );

  // Miroir local du recalcul serveur : plus aucune anomalie ouverte, la
  // mission redevient ce que ses horaires disent (le refetch confirme).
  const hasOpen = anomalies.some((anomaly) => (anomaly.status ?? "open") === "open");
  const statut: Status = hasOpen
    ? "anomalie"
    : pointage.depart
      ? "termine"
      : pointage.arrivee
        ? "enCours"
        : pointage.statut;

  return { ...pointage, anomalies, statut };
}

export const Route = createFileRoute("/pointages")({
  component: Pointages,
  head: () => ({
    meta: [
      { title: "Pointages — Karibu Dagoni" },
      { name: "description", content: "Historique récent des pointages terrain." },
    ],
  }),
});

function Pointages() {
  const karibuApi = useKaribuApi();
  const [page, setPage] = useState(1);
  const [filters, setFilters] = useState({
    dateDebut: "",
    dateFin: "",
    employeId: "",
    beneficiaryId: "",
    statut: "",
  });
  const [selected, setSelected] = useState<UiPointage | null>(null);
  const [isExporting, setIsExporting] = useState(false);

  // Filtres et pagination côté serveur : l'API répond
  // employee_id/beneficiary_id/status/du/au et la méta de pagination,
  // donc aucun historique n'est perdu derrière une première page.
  const params = useMemo(() => {
    const query: Record<string, unknown> = { page, per_page: PER_PAGE };
    if (filters.dateDebut) query["du"] = filters.dateDebut;
    if (filters.dateFin) query["au"] = filters.dateFin;
    if (filters.employeId) query["employee_id"] = filters.employeId;
    if (filters.beneficiaryId) query["beneficiary_id"] = filters.beneficiaryId;
    if (filters.statut) query["status"] = uiStatusToApi[filters.statut as Status];
    return query;
  }, [page, filters]);

  const { data, status, isUsingFallback, execute: refetch } = useSafePointages(params, false);
  const paramsKey = JSON.stringify(params);
  useEffect(() => {
    void refetch();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [paramsKey]);
  const { data: beneficiariesData } = useSafeBeneficiaries({ page: 1, per_page: 100 });
  const { data: teamData } = useSafeTeamMembers({ page: 1, per_page: 100 });

  const beneficiaries = useMemo(
    () =>
      (beneficiariesData?.data ?? []).map((item) => ({
        id: String((item as Record<string, unknown>)["id"]),
        name: beneficiaryName(item) ?? "Bénéficiaire",
      })),
    [beneficiariesData],
  );
  const employees = useMemo(
    () =>
      (teamData?.data ?? [])
        .filter((member) => (member as Record<string, unknown>)["role"] === "employee")
        .map((member) => ({
          id: String((member as Record<string, unknown>)["id"]),
          name: beneficiaryName(member) ?? "Employé",
        })),
    [teamData],
  );
  const beneficiaryNames = useMemo(
    () => new Map(beneficiaries.map((item) => [item.id, item.name])),
    [beneficiaries],
  );
  const pointages = useMemo(() => {
    const names = new Map(beneficiaries.map((item) => [item.id, item.name]));
    return (data?.data ?? []).map((item) => toUiPointage(item, names));
  }, [data, beneficiaries]);

  const pagination = data?.pagination;
  const total = pagination?.total ?? 0;
  const isLoading = status === "pending";

  // Tout changement de filtre repart de la première page : rester sur une
  // page 3 qui n'existe plus sous le nouveau filtre afficherait un vide trompeur.
  const updateFilters = (patch: Partial<typeof filters>) => {
    setFilters((previous) => ({ ...previous, ...patch }));
    setPage(1);
  };

  const reset = () => {
    setFilters({ dateDebut: "", dateFin: "", employeId: "", beneficiaryId: "", statut: "" });
    setPage(1);
  };

  // Le CSV couvre le jeu filtré complet, pas seulement la page affichée :
  // on balaie les pages du serveur (200 lignes max chacune) avant d'écrire.
  const exportCsv = async () => {
    setIsExporting(true);
    try {
      const all: UiPointage[] = [];
      let exportPage = 1;
      let lastPage = pagination?.last_page ?? 1;
      while (exportPage <= lastPage) {
        const result = await karibuApi.pointages.listPointages({
          ...params,
          page: exportPage,
          per_page: EXPORT_PER_PAGE,
        });
        all.push(...result.data.map((item) => toUiPointage(item, beneficiaryNames)));
        lastPage = result.pagination.last_page;
        exportPage += 1;
      }
      writeCsv(all);
    } catch {
      // Repli : exporter au moins la page affichée plutôt que rien.
      writeCsv(pointages);
    } finally {
      setIsExporting(false);
    }
  };

  const writeCsv = (items: UiPointage[]) => {
    const rows = [
      ["Date", "Employé", "Bénéficiaire", "Arrivée", "Départ", "Durée", "Localisation", "Statut"],
      ...items.map((item) => [
        item.date,
        item.employeNom,
        item.beneficiaryNom ?? "",
        item.arrivee?.heure ?? "-",
        item.depart?.heure ?? "-",
        item.duree ?? "-",
        item.localisation ?? "-",
        statusLabels[item.statut],
      ]),
    ];
    const csv = rows
      .map((row) => row.map((value) => `"${String(value).replaceAll('"', '""')}"`).join(","))
      .join("\n");
    const url = URL.createObjectURL(new Blob([csv], { type: "text/csv;charset=utf-8" }));
    const link = document.createElement("a");
    link.href = url;
    link.download = "pointages.csv";
    link.click();
    URL.revokeObjectURL(url);
  };

  return (
    <AdminLayout allowedRoles={["tenant_admin"]}>
      <div className="min-h-screen px-lg py-xl">
        <div className="mx-auto flex max-w-container-max flex-col gap-lg">
          <header className="flex flex-col justify-between gap-md md:flex-row md:items-end">
            <div>
              <h1 className="font-display-lg text-display-lg text-primary">Pointages</h1>
              <p className="mt-xs font-body-lg text-on-surface-variant">
                Historique récent des pointages terrain.
              </p>
            </div>
            {status !== "pending" && total > 0 && (
              <button
                className="flex items-center gap-xs rounded-full bg-primary px-lg py-sm text-on-primary disabled:opacity-50"
                disabled={isExporting}
                onClick={() => void exportCsv()}
                type="button"
              >
                <Download className="size-5" />
                {isExporting ? "Export en cours…" : "Exporter CSV"}
              </button>
            )}
          </header>

          {isUsingFallback && (
            <div className="rounded-xl bg-warning-container p-md text-body-md text-on-warning-container">
              Mode démonstration : les données affichées sont temporaires car l'API n'est pas
              joignable.
            </div>
          )}

          <section className="rounded-xl bg-surface-container-lowest p-md shadow-sm">
            <h2 className="mb-md font-headline-md text-headline-md text-on-surface">
              Filtres des pointages
            </h2>
            <div className="grid grid-cols-1 gap-sm md:grid-cols-5">
              <label className="flex flex-col gap-xs">
                <span className="text-caption text-on-surface-variant">Date début</span>
                <input
                  className="rounded-lg bg-surface-container-low px-sm py-sm"
                  type="date"
                  value={filters.dateDebut}
                  onChange={(event) => updateFilters({ dateDebut: event.target.value })}
                />
              </label>
              <label className="flex flex-col gap-xs">
                <span className="text-caption text-on-surface-variant">Date fin</span>
                <input
                  className="rounded-lg bg-surface-container-low px-sm py-sm"
                  type="date"
                  value={filters.dateFin}
                  onChange={(event) => updateFilters({ dateFin: event.target.value })}
                />
              </label>
              <label className="flex flex-col gap-xs">
                <span className="text-caption text-on-surface-variant">Employé</span>
                <select
                  className="rounded-lg bg-surface-container-low px-sm py-sm"
                  value={filters.employeId}
                  onChange={(event) => updateFilters({ employeId: event.target.value })}
                >
                  <option value="">Tous</option>
                  {employees.map((employee) => (
                    <option key={employee.id} value={employee.id}>
                      {employee.name}
                    </option>
                  ))}
                </select>
              </label>
              <label className="flex flex-col gap-xs">
                <span className="text-caption text-on-surface-variant">Bénéficiaire</span>
                <select
                  className="rounded-lg bg-surface-container-low px-sm py-sm"
                  value={filters.beneficiaryId}
                  onChange={(event) => updateFilters({ beneficiaryId: event.target.value })}
                >
                  <option value="">Tous</option>
                  {beneficiaries.map((beneficiary) => (
                    <option key={beneficiary.id} value={beneficiary.id}>
                      {beneficiary.name}
                    </option>
                  ))}
                </select>
              </label>
              <label className="flex flex-col gap-xs">
                <span className="text-caption text-on-surface-variant">Statut</span>
                <select
                  className="rounded-lg bg-surface-container-low px-sm py-sm"
                  value={filters.statut}
                  onChange={(event) => updateFilters({ statut: event.target.value })}
                >
                  <option value="">Tous</option>
                  {Object.entries(statusLabels).map(([value, label]) => (
                    <option key={value} value={value}>
                      {label}
                    </option>
                  ))}
                </select>
              </label>
            </div>
            {Object.values(filters).some(Boolean) && (
              <button
                className="mt-md rounded-full bg-surface-container-high px-md py-sm text-label-md text-on-surface"
                onClick={reset}
                type="button"
              >
                Réinitialiser
              </button>
            )}
          </section>

          <section className="overflow-hidden rounded-xl bg-surface-container-lowest shadow-sm">
            <div className="border-b border-outline-variant/20 px-md py-md">
              <h2 className="font-headline-md text-headline-md text-on-surface">
                Historique des pointages
              </h2>
            </div>
            {isLoading ? (
              <div className="p-xl text-center text-body-md text-on-surface-variant">
                Chargement des pointages…
              </div>
            ) : pointages.length === 0 ? (
              <div className="p-xl text-center text-body-md text-on-surface-variant">
                Aucun pointage.
              </div>
            ) : (
              <div className="overflow-x-auto">
                <table className="w-full text-left">
                  <thead className="bg-surface-container-low">
                    <tr>
                      {["Employé", "Bénéficiaire", "Date", "Localisation", "Statut"].map(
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
                    {pointages.map((item) => (
                      <tr
                        className="cursor-pointer border-t border-outline-variant/20 hover:bg-surface-container-low"
                        key={item.id}
                        onClick={() => setSelected(item)}
                      >
                        <td className="px-md py-md font-headline-md text-on-surface">
                          {item.employeNom}
                        </td>
                        <td className="px-md py-md text-on-surface-variant">
                          {item.beneficiaryNom ?? "-"}
                        </td>
                        <td className="px-md py-md text-on-surface-variant">
                          {new Date(item.date).toLocaleDateString("fr-FR")}
                        </td>
                        <td className="px-md py-md text-on-surface-variant">
                          {item.localisation ?? "-"}
                        </td>
                        <td className="px-md py-md">
                          <span
                            className={`rounded-full px-sm py-xs text-caption ${statusClasses[item.statut]}`}
                          >
                            {statusLabels[item.statut]}
                          </span>
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
            <div className="flex flex-col items-center justify-between gap-sm border-t border-outline-variant/20 px-md py-md md:flex-row">
              <p className="font-caption text-caption text-on-surface-variant">
                Page {pagination?.current_page ?? page} sur {pagination?.last_page ?? 1} · {total}{" "}
                pointage{total > 1 ? "s" : ""}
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
          </section>
        </div>
      </div>
      {selected && (
        <PointageDetail
          pointage={selected}
          onClose={() => setSelected(null)}
          onAnomalyResolved={(updated) => {
            setSelected((current) => (current ? applyAnomalyUpdate(current, updated) : current));
            void refetch();
          }}
        />
      )}
    </AdminLayout>
  );
}

// Les pièces sont stockées en data URI complète (« data:image/png;base64,… ») ;
// le préfixe est ajouté par tolérance pour d'éventuelles anciennes valeurs brutes.
function toImageSrc(value?: string | undefined): string | null {
  if (!value) return null;
  return value.startsWith("data:") ? value : `data:image/png;base64,${value}`;
}

function MediaImage({
  label,
  value,
  kind,
}: {
  label: string;
  value?: string | undefined;
  kind: "photo" | "signature";
}) {
  const src = toImageSrc(value);

  return (
    <figure className="flex flex-col gap-xs">
      <figcaption className="text-caption text-on-surface-variant">{label}</figcaption>
      {src ? (
        <img
          alt={label}
          className={
            kind === "signature"
              ? "h-24 w-full rounded-lg border border-outline-variant/30 bg-white object-contain p-xs"
              : "h-40 w-full rounded-lg border border-outline-variant/30 object-cover"
          }
          src={src}
        />
      ) : (
        <span className="rounded-lg bg-surface px-sm py-xs text-caption text-on-surface-variant">
          Aucune
        </span>
      )}
    </figure>
  );
}

function MediaColumn({
  label,
  media,
  emptyLabel = "Aucun élément.",
}: {
  label: string;
  media:
    | {
        photo?: string | undefined;
        signatureEmploye?: string | undefined;
        signatureBeneficiaire?: string | undefined;
      }
    | undefined;
  emptyLabel?: string;
}) {
  return (
    <div className="flex flex-col gap-sm rounded-xl bg-surface-container-low p-md">
      <h4 className="font-label-md text-label-md text-on-surface">{label}</h4>
      {media ? (
        <>
          <MediaImage kind="photo" label="Photo" value={media.photo} />
          <MediaImage
            kind="signature"
            label="Signature de l'employé"
            value={media.signatureEmploye}
          />
          <MediaImage
            kind="signature"
            label="Signature du bénéficiaire"
            value={media.signatureBeneficiaire}
          />
        </>
      ) : (
        <span className="text-caption text-on-surface-variant">{emptyLabel}</span>
      )}
    </div>
  );
}

function PointageDetail({
  pointage,
  onClose,
  onAnomalyResolved,
}: {
  pointage: UiPointage;
  onClose: () => void;
  onAnomalyResolved: (anomaly: ApiPointageAnomaly) => void;
}) {
  const location = pointage.arrivee?.localisation ?? pointage.depart?.localisation;
  const mapUrl = location ? createOpenStreetMapUrl(location.lat, location.lng) : null;
  const resolveMutation = useResolvePointageAnomaly();
  const karibuApi = useKaribuApi();
  const [resolution, setResolution] = useState<{
    anomalyId: string;
    action: "resolved" | "dismissed";
  } | null>(null);
  const [note, setNote] = useState("");
  const [feedback, setFeedback] = useState<string | null>(null);

  // La liste ne porte que les colonnes légères : signatures et photos ne
  // sont lisibles que sur la fiche complète, chargée à l'ouverture du panneau.
  const [detail, setDetail] = useState<UiPointage | null>(null);
  const [mediaStatus, setMediaStatus] = useState<"pending" | "success" | "error">("pending");
  const [mediaError, setMediaError] = useState<string | null>(null);

  useEffect(() => {
    let cancelled = false;
    setMediaStatus("pending");
    setMediaError(null);

    (async () => {
      try {
        const full = await karibuApi.pointages.getPointage(pointage.id);
        if (cancelled) return;
        setDetail(toUiPointage(full));
        setMediaStatus("success");
      } catch (error) {
        if (cancelled) return;
        setMediaError(userMessageForError(error));
        setMediaStatus("error");
      }
    })();

    return () => {
      cancelled = true;
    };
  }, [karibuApi, pointage.id]);

  const openCount = (pointage.anomalies ?? []).filter(
    (anomaly) => (anomaly.status ?? "open") === "open",
  ).length;

  const openResolution = (anomalyId: string, action: "resolved" | "dismissed") => {
    setNote("");
    setFeedback(null);
    setResolution({ anomalyId, action });
  };

  const submitResolution = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (!resolution) return;

    try {
      const updated = await resolveMutation.execute(pointage.id, resolution.anomalyId, {
        action: resolution.action,
        note: note.trim() || undefined,
      });
      setResolution(null);
      onAnomalyResolved(updated);
    } catch (error) {
      setFeedback(error instanceof Error ? error.message : "L'enregistrement a échoué.");
    }
  };

  return (
    <>
      <div className="fixed inset-0 z-[60] flex justify-end bg-on-surface/40" onClick={onClose}>
        <aside
          className="h-full w-full max-w-xl overflow-y-auto bg-surface p-lg shadow-2xl"
          onClick={(event) => event.stopPropagation()}
        >
          <div className="flex items-start justify-between">
            <div>
              <h2 className="font-headline-lg text-headline-lg text-on-surface">
                Détail du pointage
              </h2>
              <p className="mt-xs text-body-md text-on-surface-variant">
                {pointage.employeNom} —{" "}
                {new Date(pointage.date).toLocaleDateString("fr-FR", {
                  weekday: "long",
                  day: "numeric",
                  month: "long",
                  year: "numeric",
                })}
              </p>
            </div>
            <button
              aria-label="Fermer"
              className="rounded-full p-xs hover:bg-surface-container-high"
              onClick={onClose}
              type="button"
            >
              <X className="size-5" />
            </button>
          </div>
          <div className="mt-lg flex flex-col gap-lg">
            <section>
              <h3 className="font-headline-md text-headline-md text-on-surface">Résumé</h3>
              <div className="mt-sm grid grid-cols-2 gap-sm text-body-md">
                <p>
                  <span className="block text-caption text-on-surface-variant">Employé</span>
                  {pointage.employeNom}
                </p>
                <p>
                  <span className="block text-caption text-on-surface-variant">Statut</span>
                  <span
                    className={`rounded-full px-sm py-xs text-caption ${statusClasses[pointage.statut]}`}
                  >
                    {statusLabels[pointage.statut]}
                  </span>
                </p>
                {pointage.beneficiaryNom && (
                  <p>
                    <span className="block text-caption text-on-surface-variant">Bénéficiaire</span>
                    {pointage.beneficiaryNom}
                  </p>
                )}
                {pointage.localisation && (
                  <p>
                    <span className="block text-caption text-on-surface-variant">Localisation</span>
                    {pointage.localisation}
                  </p>
                )}
              </div>
            </section>
            <section>
              <h3 className="font-headline-md text-headline-md text-on-surface">Horaires</h3>
              <div className="mt-sm grid grid-cols-3 gap-sm rounded-xl bg-surface-container-low p-md text-body-md">
                <p>
                  <span className="block text-caption text-on-surface-variant">Arrivée</span>
                  {pointage.arrivee?.heure ?? "-"}
                </p>
                <p>
                  <span className="block text-caption text-on-surface-variant">Départ</span>
                  {pointage.depart?.heure ?? "-"}
                </p>
                <p>
                  <span className="block text-caption text-on-surface-variant">Durée</span>
                  {pointage.duree ?? "-"}
                </p>
              </div>
              <p className="mt-xs text-caption text-on-surface-variant">
                Horaires enregistrés automatiquement au moment du pointage : ils ne peuvent pas être
                modifiés.
              </p>
            </section>
            <section>
              <h3 className="font-headline-md text-headline-md text-on-surface">
                Signatures et photos
              </h3>
              {mediaStatus === "pending" && (
                <p className="mt-sm rounded-xl bg-surface-container-low p-md text-body-md text-on-surface-variant">
                  Chargement des pièces…
                </p>
              )}
              {mediaStatus === "error" && (
                <p className="mt-sm rounded-xl bg-error-container/30 p-md text-body-md text-on-error-container">
                  Impossible de charger les pièces : {mediaError}
                </p>
              )}
              {mediaStatus === "success" && (
                <div className="mt-sm grid grid-cols-1 gap-sm md:grid-cols-2">
                  <MediaColumn label="Arrivée" media={detail?.arrivee} />
                  <MediaColumn
                    emptyLabel="Départ non pointé."
                    label="Départ"
                    media={detail?.depart}
                  />
                </div>
              )}
            </section>
            {pointage.anomalies && pointage.anomalies.length > 0 && (
              <section>
                <h3 className="font-headline-md text-headline-md text-error">
                  Anomalies détectées
                  {openCount > 0 && (
                    <span className="ml-xs rounded-full bg-error px-sm py-xs font-label-md text-on-error">
                      {openCount} ouverte{openCount > 1 ? "s" : ""}
                    </span>
                  )}
                </h3>
                <div className="mt-sm flex flex-col gap-sm">
                  {pointage.anomalies.map((anomaly) => {
                    const isOpen = (anomaly.status ?? "open") === "open";
                    return (
                      <div
                        className={`rounded-lg p-sm ${anomalyStatusClasses[anomaly.status ?? "open"]}`}
                        key={anomaly.id ?? anomaly.type}
                      >
                        <div className="flex items-start justify-between gap-sm">
                          <strong>
                            {anomalyLabels[anomaly.type] ?? anomaly.type.replaceAll("_", " ")}
                          </strong>
                          <span className="rounded-full bg-surface/60 px-xs py-xs text-caption">
                            {anomalyStatusLabels[anomaly.status ?? "open"]}
                          </span>
                        </div>
                        {anomaly.message && <p className="mt-xs text-caption">{anomaly.message}</p>}
                        {anomaly.resolutionNote && (
                          <p className="mt-xs text-caption italic">
                            Note : {anomaly.resolutionNote}
                          </p>
                        )}
                        {isOpen && anomaly.id && (
                          <div className="mt-sm flex gap-xs">
                            <button
                              className="rounded-full bg-primary px-sm py-xs text-caption text-on-primary"
                              onClick={() => openResolution(anomaly.id ?? "", "resolved")}
                              type="button"
                            >
                              Résoudre
                            </button>
                            <button
                              className="rounded-full bg-surface/70 px-sm py-xs text-caption text-on-surface"
                              onClick={() => openResolution(anomaly.id ?? "", "dismissed")}
                              type="button"
                            >
                              Justifier
                            </button>
                          </div>
                        )}
                      </div>
                    );
                  })}
                </div>
              </section>
            )}
            {location ? (
              <section>
                <h3 className="font-headline-md text-headline-md text-on-surface">Localisation</h3>
                <div className="mt-sm overflow-hidden rounded-xl bg-surface-container-low text-body-md">
                  <iframe
                    className="h-64 w-full border-0"
                    src={mapUrl ?? undefined}
                    title={`Localisation de ${pointage.employeNom}`}
                    loading="lazy"
                  />
                  <div className="p-md">
                    <p>Latitude : {location.lat}</p>
                    <p>Longitude : {location.lng}</p>
                    <p>Adresse : {location.adresse ?? "-"}</p>
                  </div>
                </div>
              </section>
            ) : null}
          </div>
        </aside>
      </div>
      {resolution && (
        <div className="fixed inset-0 z-[70] flex items-center justify-center bg-on-surface/50 px-md py-lg">
          <form
            className="my-auto w-full max-w-md rounded-2xl bg-surface p-lg shadow-2xl"
            onSubmit={submitResolution}
          >
            <div className="mb-md flex items-start justify-between">
              <h3 className="font-headline-md text-headline-md text-on-surface">
                {resolution.action === "resolved" ? "Résoudre l'anomalie" : "Justifier l'anomalie"}
              </h3>
              <button
                aria-label="Fermer la boîte de dialogue"
                className="rounded-full p-xs text-on-surface-variant hover:bg-surface-container-high"
                onClick={() => setResolution(null)}
                type="button"
              >
                <X className="size-5" />
              </button>
            </div>
            <p className="mb-md text-body-md text-on-surface-variant">
              {resolution.action === "resolved"
                ? "Le fait signalé est corrigé. Une note facultative reste attachée au traitement."
                : "Expliquez pourquoi cette anomalie ne vaut pas : la note est enregistrée et reste visible en cas de contrôle."}
            </p>
            <label className="flex flex-col gap-xs">
              <span className="text-caption text-on-surface-variant">
                Note {resolution.action === "dismissed" ? "(obligatoire)" : "(facultative)"}
              </span>
              <textarea
                className="min-h-24 rounded-lg border border-outline-variant bg-surface-container-low p-sm"
                maxLength={2000}
                required={resolution.action === "dismissed"}
                value={note}
                onChange={(event) => setNote(event.target.value)}
              />
            </label>
            {feedback && <p className="mt-sm text-body-md text-error">{feedback}</p>}
            <div className="mt-md flex justify-end gap-sm">
              <button
                className="rounded-full bg-surface-container-high px-md py-sm text-label-md text-on-surface"
                onClick={() => setResolution(null)}
                type="button"
              >
                Annuler
              </button>
              <button
                className="rounded-full bg-primary px-md py-sm text-label-md text-on-primary disabled:opacity-50"
                disabled={
                  resolveMutation.status === "pending" ||
                  (resolution.action === "dismissed" && note.trim().length === 0)
                }
                type="submit"
              >
                {resolveMutation.status === "pending" ? "Enregistrement…" : "Confirmer"}
              </button>
            </div>
          </form>
        </div>
      )}
    </>
  );
}

function createOpenStreetMapUrl(lat: number, lng: number) {
  const padding = 0.01;
  const bbox = `${lng - padding},${lat - padding},${lng + padding},${lat + padding}`;
  return `https://www.openstreetmap.org/export/embed.html?bbox=${encodeURIComponent(bbox)}&layer=mapnik&marker=${lat},${lng}`;
}

import { createFileRoute } from "@tanstack/react-router";
import { useMemo, useState, type FormEvent } from "react";
import { Download, X } from "lucide-react";
import { AdminLayout } from "@/components/AdminLayout";
import { useSafePointages } from "@/api/hooks/safe-hooks";
import { useResolvePointageAnomaly, useUpdatePointage } from "@/api/hooks/mutations";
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
        signature?: string | undefined;
      }
    | undefined;
  depart?:
    | {
        heure?: string | undefined;
        timestamp?: string | undefined;
        localisation?: { lat: number; lng: number; adresse?: string | undefined } | undefined;
        photo?: string | undefined;
        signature?: string | undefined;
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

function toUiPointage(apiPointage: ApiPointage): UiPointage {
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
  if (arrival && departure) {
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
    beneficiaryNom: getStringField(raw, [
      "beneficiary_name",
      "beneficiaire_nom",
      "beneficiaryNom",
      "beneficiaire",
    ]),
    date: raw.date,
    statut,
    localisation:
      getStringField(raw, ["location", "adresse", "address", "site", "localisation"]) ??
      toLocation(raw["location"])?.adresse,
    arrivee: arrival
      ? {
          heure: toTimeString(arrival),
          timestamp: arrival,
          localisation: toLocation(raw["arrival_location"] ?? raw["arrival_localisation"]),
          photo: getStringField(raw, ["arrival_photo", "arrivalPhoto", "photo_arrivee"]),
          signature: getStringField(raw, [
            "arrival_signature",
            "arrivalSignature",
            "signature_arrivee",
          ]),
        }
      : undefined,
    depart: departure
      ? {
          heure: toTimeString(departure),
          timestamp: departure,
          localisation: toLocation(raw["departure_location"] ?? raw["departure_localisation"]),
          photo: getStringField(raw, ["departure_photo", "departurePhoto", "photo_depart"]),
          signature: getStringField(raw, [
            "departure_signature",
            "departureSignature",
            "signature_depart",
          ]),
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

function matchesStringFilter(value: string | undefined, filter: string): boolean {
  if (!filter) return true;
  if (!value) return false;
  return value === filter || value.toLowerCase().includes(filter.toLowerCase());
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
  const {
    data,
    status,
    isUsingFallback,
    execute: refetch,
  } = useSafePointages({ page: 1, per_page: 50 });
  const pointages = useMemo(() => (data?.data ?? []).map(toUiPointage), [data]);

  const [filters, setFilters] = useState({
    dateDebut: "",
    dateFin: "",
    employeId: "",
    beneficiaryId: "",
    statut: "",
  });
  const [selected, setSelected] = useState<UiPointage | null>(null);

  const filtered = useMemo(
    () =>
      pointages.filter((item) => {
        const matchesStart = !filters.dateDebut || item.date >= filters.dateDebut;
        const matchesEnd = !filters.dateFin || item.date <= filters.dateFin;
        const matchesEmployee =
          !filters.employeId ||
          item.employeId === filters.employeId ||
          matchesStringFilter(item.employeNom, filters.employeId);
        const matchesBeneficiary =
          !filters.beneficiaryId ||
          item.beneficiaryId === filters.beneficiaryId ||
          matchesStringFilter(item.beneficiaryNom, filters.beneficiaryId);
        const matchesStatus = !filters.statut || item.statut === filters.statut;
        return matchesStart && matchesEnd && matchesEmployee && matchesBeneficiary && matchesStatus;
      }),
    [filters, pointages],
  );

  const reset = () =>
    setFilters({ dateDebut: "", dateFin: "", employeId: "", beneficiaryId: "", statut: "" });

  const exportCsv = () => {
    const rows = [
      ["Date", "Employé", "Bénéficiaire", "Arrivée", "Départ", "Durée", "Localisation", "Statut"],
      ...filtered.map((item) => [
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
            {status !== "pending" && filtered.length > 0 && (
              <button
                className="flex items-center gap-xs rounded-full bg-primary px-lg py-sm text-on-primary"
                onClick={exportCsv}
                type="button"
              >
                <Download className="size-5" />
                Exporter CSV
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
                  onChange={(event) => setFilters({ ...filters, dateDebut: event.target.value })}
                />
              </label>
              <label className="flex flex-col gap-xs">
                <span className="text-caption text-on-surface-variant">Date fin</span>
                <input
                  className="rounded-lg bg-surface-container-low px-sm py-sm"
                  type="date"
                  value={filters.dateFin}
                  onChange={(event) => setFilters({ ...filters, dateFin: event.target.value })}
                />
              </label>
              <label className="flex flex-col gap-xs">
                <span className="text-caption text-on-surface-variant">Employé</span>
                <select
                  className="rounded-lg bg-surface-container-low px-sm py-sm"
                  value={filters.employeId}
                  onChange={(event) => setFilters({ ...filters, employeId: event.target.value })}
                >
                  <option value="">Tous</option>
                  <option value="1">Fatima M'Bae</option>
                  <option value="2">Ibrahim Ali</option>
                </select>
              </label>
              <label className="flex flex-col gap-xs">
                <span className="text-caption text-on-surface-variant">Bénéficiaire</span>
                <select
                  className="rounded-lg bg-surface-container-low px-sm py-sm"
                  value={filters.beneficiaryId}
                  onChange={(event) =>
                    setFilters({ ...filters, beneficiaryId: event.target.value })
                  }
                >
                  <option value="">Tous</option>
                  <option value="1">Fatima M'Bae</option>
                  <option value="2">Mariam Saïd</option>
                  <option value="3">Moussa Ahamada</option>
                </select>
              </label>
              <label className="flex flex-col gap-xs">
                <span className="text-caption text-on-surface-variant">Statut</span>
                <select
                  className="rounded-lg bg-surface-container-low px-sm py-sm"
                  value={filters.statut}
                  onChange={(event) => setFilters({ ...filters, statut: event.target.value })}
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
            {status === "pending" ? (
              <div className="p-xl text-center text-body-md text-on-surface-variant">
                Chargement des pointages…
              </div>
            ) : filtered.length === 0 ? (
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
                    {filtered.map((item) => (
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
          onCorrected={(updated) => {
            setSelected((current) => (current ? toUiPointage(updated) : current));
            void refetch();
          }}
        />
      )}
    </AdminLayout>
  );
}

function PointageDetail({
  pointage,
  onClose,
  onAnomalyResolved,
  onCorrected,
}: {
  pointage: UiPointage;
  onClose: () => void;
  onAnomalyResolved: (anomaly: ApiPointageAnomaly) => void;
  onCorrected: (updated: ApiPointage) => void;
}) {
  const location = pointage.arrivee?.localisation ?? pointage.depart?.localisation;
  const mapUrl = location ? createOpenStreetMapUrl(location.lat, location.lng) : null;
  const resolveMutation = useResolvePointageAnomaly();
  const updateMutation = useUpdatePointage();
  const [resolution, setResolution] = useState<{
    anomalyId: string;
    action: "resolved" | "dismissed";
  } | null>(null);
  const [note, setNote] = useState("");
  const [feedback, setFeedback] = useState<string | null>(null);
  const [correction, setCorrection] = useState({
    arrival: pointage.arrivee?.heure ?? "",
    departure: pointage.depart?.heure ?? "",
  });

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

  // La correction d'horaires est laissée à la discrétion de l'administration ;
  // le serveur rejoue la détection d'anomalies sur les nouvelles valeurs et
  // lève/rejoue les constats automatiques en conséquence.
  const submitCorrection = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    setFeedback(null);

    const arrival = correction.arrival.trim();
    const departure = correction.departure.trim();
    if (!arrival) {
      setFeedback("L'heure d'arrivée est obligatoire.");
      return;
    }

    try {
      const updated = await updateMutation.execute(pointage.id, {
        arrival_time: arrival,
        ...(departure ? { departure_time: departure } : { departure_time: null }),
      });
      setFeedback("Le pointage a été corrigé.");
      onCorrected(updated as ApiPointage);
    } catch (error) {
      setFeedback(error instanceof Error ? error.message : "La correction a échoué.");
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
            </section>
            <section>
              <h3 className="font-headline-md text-headline-md text-on-surface">
                Corriger les horaires
              </h3>
              <form
                className="mt-sm flex flex-wrap items-end gap-sm rounded-xl bg-surface-container-low p-md"
                onSubmit={submitCorrection}
              >
                <label className="flex flex-col gap-xs">
                  <span className="text-caption text-on-surface-variant">Arrivée</span>
                  <input
                    className="rounded-lg bg-surface-container-lowest px-sm py-xs text-on-surface"
                    onChange={(event) =>
                      setCorrection({ ...correction, arrival: event.target.value })
                    }
                    required
                    type="time"
                    value={correction.arrival}
                  />
                </label>
                <label className="flex flex-col gap-xs">
                  <span className="text-caption text-on-surface-variant">Départ</span>
                  <input
                    className="rounded-lg bg-surface-container-lowest px-sm py-xs text-on-surface"
                    onChange={(event) =>
                      setCorrection({ ...correction, departure: event.target.value })
                    }
                    type="time"
                    value={correction.departure}
                  />
                </label>
                <button
                  className="rounded-full bg-primary px-md py-sm text-caption text-on-primary disabled:opacity-50"
                  disabled={updateMutation.status === "pending"}
                  type="submit"
                >
                  {updateMutation.status === "pending" ? "Enregistrement…" : "Appliquer"}
                </button>
              </form>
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
            {(pointage.arrivee?.photo || pointage.depart?.photo) && (
              <section>
                <h3 className="font-headline-md text-headline-md text-on-surface">Photos</h3>
                <div className="mt-sm grid grid-cols-2 gap-sm">
                  {pointage.arrivee?.photo && (
                    <img
                      alt="Photo d'arrivée"
                      className="max-h-64 rounded-lg object-cover"
                      src={pointage.arrivee.photo}
                    />
                  )}
                  {pointage.depart?.photo && (
                    <img
                      alt="Photo de départ"
                      className="max-h-64 rounded-lg object-cover"
                      src={pointage.depart.photo}
                    />
                  )}
                </div>
              </section>
            )}
            {(pointage.arrivee?.signature || pointage.depart?.signature) && (
              <section>
                <h3 className="font-headline-md text-headline-md text-on-surface">Signatures</h3>
                <div className="mt-sm grid grid-cols-2 gap-sm">
                  {pointage.arrivee?.signature && (
                    <img
                      alt="Signature d'arrivée"
                      className="h-20 rounded-lg border border-outline-variant object-contain"
                      src={pointage.arrivee.signature}
                    />
                  )}
                  {pointage.depart?.signature && (
                    <img
                      alt="Signature de départ"
                      className="h-20 rounded-lg border border-outline-variant object-contain"
                      src={pointage.depart.signature}
                    />
                  )}
                </div>
              </section>
            )}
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

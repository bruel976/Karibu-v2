import { X } from "lucide-react";
import type { ReactNode } from "react";

/** Formate une quantité en minutes en durée lisible ("7 h 00"). */
export function formatMinutes(minutes: number): string {
  const hours = Math.floor(minutes / 60);
  const mins = Math.round(minutes % 60);
  if (hours === 0) return `${mins} min`;
  return mins === 0 ? `${hours} h` : `${hours} h ${mins.toString().padStart(2, "0")}`;
}

/** "2026-08" → "août 2026" */
export function formatPeriod(period: string): string {
  const [year, month] = period.split("-").map(Number);
  if (!year || !month) return period;
  return new Date(year, month - 1, 1).toLocaleDateString("fr-FR", {
    month: "long",
    year: "numeric",
  });
}

/** Période courante au format "YYYY-MM" attendu par l'API. */
export function currentPeriod(): string {
  const now = new Date();
  return `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, "0")}`;
}

export function readString(value: unknown, fallback = ""): string {
  return typeof value === "string" ? value : fallback;
}

export function readNumber(value: unknown, fallback = 0): number {
  return typeof value === "number" && Number.isFinite(value) ? value : fallback;
}

export function readStringArray(value: unknown): string[] {
  return Array.isArray(value)
    ? value.filter((item): item is string => typeof item === "string")
    : [];
}

/** Libellés des logiciels de paie cibles. */
export const TARGET_SOFTWARE_LABELS: Record<string, string> = {
  generic: "CSV générique",
  sage100: "Sage 100 (Paie & RH)",
  silae: "Silae",
};

/** En-tête de section (titre + description + action principale). */
export function SectionHeader({
  title,
  description,
  action,
}: {
  title: string;
  description: string;
  action?: ReactNode;
}) {
  return (
    <div className="flex flex-col justify-between gap-md md:flex-row md:items-center">
      <div>
        <h2 className="font-headline-md text-headline-md text-on-surface">{title}</h2>
        <p className="mt-xs text-body-md text-on-surface-variant">{description}</p>
      </div>
      {action}
    </div>
  );
}

/** Modale simple reprenant le style des formulaires existants. */
export function FormModal({
  title,
  subtitle,
  onClose,
  children,
}: {
  title: string;
  subtitle?: string;
  onClose: () => void;
  children: ReactNode;
}) {
  return (
    <div className="fixed inset-0 z-[60] flex items-center justify-center overflow-y-auto bg-on-surface/40 px-md py-lg">
      <div className="my-auto w-full max-w-2xl rounded-2xl bg-surface p-lg shadow-2xl">
        <div className="mb-lg flex items-start justify-between">
          <div>
            <h3 className="font-headline-lg text-headline-lg text-on-surface">{title}</h3>
            {subtitle && <p className="font-body-md text-on-surface-variant">{subtitle}</p>}
          </div>
          <button
            aria-label="Fermer le formulaire"
            className="rounded-full p-xs text-on-surface-variant hover:bg-surface-container-high"
            onClick={onClose}
            type="button"
          >
            <X className="size-5" />
          </button>
        </div>
        {children}
      </div>
    </div>
  );
}

export const inputClass =
  "rounded-lg border border-outline-variant bg-surface-container-low p-sm outline-none focus:ring-2 focus:ring-primary/20";

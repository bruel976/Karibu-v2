import { useEffect, useMemo, useState, type FormEvent } from "react";
import { Lock, Plus, Trash2 } from "lucide-react";
import { useSafePayrollPeriods } from "@/api/hooks/safe-hooks";
import {
  useCreatePayrollPeriod,
  useDeletePayrollPeriod,
  useUpdatePayrollPeriod,
} from "@/api/hooks/mutations";
import { SectionHeader, FormModal, inputClass } from "./shared";

const PERIOD_PATTERN = /^\d{4}-(0[1-9]|1[0-2])$/;

const MONTH_LABELS = [
  "Janvier",
  "Février",
  "Mars",
  "Avril",
  "Mai",
  "Juin",
  "Juillet",
  "Août",
  "Septembre",
  "Octobre",
  "Novembre",
  "Décembre",
];

function periodLabel(period: string): string {
  const match = PERIOD_PATTERN.exec(period);
  if (!match) return period;
  const year = Number(period.slice(0, 4));
  const month = Number(period.slice(5, 7));
  return `${MONTH_LABELS[month - 1]} ${year}`;
}

function formatDateTime(isoDate: string | null | undefined): string {
  if (!isoDate) return "—";
  const date = new Date(isoDate);
  if (Number.isNaN(date.getTime())) return "—";
  const pad = (value: number) => String(value).padStart(2, "0");
  return `${pad(date.getDate())}/${pad(date.getMonth() + 1)}/${date.getFullYear()} ${pad(date.getHours())}:${pad(date.getMinutes())}`;
}

/**
 * Périodes de paie mensuelles. La clôture fige le mois : plus aucune
 * correction de pointage n'y est possible et l'évènement `period.closed`
 * part vers les webhooks du tenant.
 */
export function PeriodsSection() {
  const [isOpen, setIsOpen] = useState(false);
  const [formPeriod, setFormPeriod] = useState("");
  const [formError, setFormError] = useState("");
  const [notice, setNotice] = useState("");

  const {
    data: periodsData,
    status,
    isUsingFallback,
    execute: refetch,
  } = useSafePayrollPeriods({ page: 1, per_page: 100 });

  const createMutation = useCreatePayrollPeriod();
  const updateMutation = useUpdatePayrollPeriod();
  const deleteMutation = useDeletePayrollPeriod();

  const periods = useMemo(
    () => [...(periodsData?.data ?? [])].sort((a, b) => b.period.localeCompare(a.period)),
    [periodsData],
  );

  useEffect(() => {
    if (!notice) return;
    const timer = setTimeout(() => setNotice(""), 5000);
    return () => clearTimeout(timer);
  }, [notice]);

  const isLoading =
    status === "pending" ||
    createMutation.status === "pending" ||
    updateMutation.status === "pending" ||
    deleteMutation.status === "pending";

  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    setFormError("");
    const period = formPeriod.trim();
    if (!PERIOD_PATTERN.test(period)) {
      setFormError("Format attendu : AAAA-MM (ex. 2026-11).");
      return;
    }
    try {
      await createMutation.execute({ period });
      setNotice(`La période ${periodLabel(period)} a été créée.`);
      setIsOpen(false);
      setFormPeriod("");
      void refetch();
    } catch (error) {
      setFormError(error instanceof Error ? error.message : "L'enregistrement a échoué.");
    }
  };

  const handleClose = async (period: { id: string; period: string }) => {
    if (
      !window.confirm(
        `Clôturer la période ${periodLabel(period.period)} ? Les pointages de ce mois ne seront plus modifiables.`,
      )
    ) {
      return;
    }
    try {
      await updateMutation.execute(period.id, { status: "closed" });
      setNotice(`La période ${periodLabel(period.period)} a été clôturée.`);
      void refetch();
    } catch (error) {
      setNotice(error instanceof Error ? error.message : "La clôture a échoué.");
    }
  };

  const handleDelete = async (period: { id: string; period: string }) => {
    if (!window.confirm(`Supprimer la période ${periodLabel(period.period)} ?`)) return;
    try {
      await deleteMutation.execute(period.id);
      setNotice("Période supprimée.");
      void refetch();
    } catch (error) {
      setNotice(error instanceof Error ? error.message : "La suppression a échoué.");
    }
  };

  return (
    <section className="flex flex-col gap-lg">
      <SectionHeader
        title="Périodes de paie"
        description="Cycle mensuel : aperçu, génération, ajustements et export, puis clôture du mois."
        action={
          <button
            className="flex items-center gap-xs rounded-full bg-primary px-lg py-sm text-on-primary"
            onClick={() => {
              setFormPeriod("");
              setFormError("");
              setIsOpen(true);
            }}
            type="button"
          >
            <Plus className="size-5" /> Nouvelle période
          </button>
        }
      />

      {isUsingFallback && (
        <div className="rounded-xl bg-warning-container p-md text-body-md text-on-warning-container">
          Mode démonstration : les données affichées sont temporaires car l'API n'est pas joignable.
        </div>
      )}

      {notice && (
        <div className="rounded-lg bg-secondary-fixed/30 px-md py-sm text-on-surface">{notice}</div>
      )}

      <div className="overflow-hidden rounded-xl bg-surface-container-lowest shadow-sm">
        {isLoading && periods.length === 0 ? (
          <div className="p-xl text-center text-body-md text-on-surface-variant">
            Chargement des périodes…
          </div>
        ) : periods.length === 0 ? (
          <div className="p-xl text-center text-body-md text-on-surface-variant">
            Aucune période déclarée.
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left">
              <thead className="bg-surface-container-low">
                <tr>
                  {["Période", "Statut", "Clôturée le", ""].map((heading) => (
                    <th className="px-md py-sm font-label-md text-on-surface-variant" key={heading}>
                      {heading}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {periods.map((period) => {
                  const closed = period.status === "closed";
                  return (
                    <tr className="border-t border-outline-variant/20" key={period.id}>
                      <td className="px-md py-md font-headline-md text-on-surface">
                        {periodLabel(period.period)}
                      </td>
                      <td className="px-md py-md">
                        <span
                          className={`rounded-full px-sm py-xs text-caption ${
                            closed
                              ? "bg-surface-container-high text-on-surface-variant"
                              : "bg-primary-fixed text-on-primary-fixed"
                          }`}
                        >
                          {closed ? "Clôturée" : "Ouverte"}
                        </span>
                      </td>
                      <td className="px-md py-md text-on-surface-variant">
                        {formatDateTime(
                          typeof period.closed_at === "string" ? period.closed_at : null,
                        )}
                      </td>
                      <td className="whitespace-nowrap px-md py-md text-right">
                        {!closed && (
                          <>
                            <button
                              aria-label="Clôturer la période"
                              className="rounded-full p-xs text-on-surface-variant hover:bg-surface-container-high hover:text-primary"
                              disabled={isLoading}
                              onClick={() => void handleClose(period)}
                              title="Clôturer la période"
                              type="button"
                            >
                              <Lock className="size-5" />
                            </button>
                            <button
                              aria-label="Supprimer la période"
                              className="rounded-full p-xs text-error hover:bg-error-container"
                              disabled={isLoading}
                              onClick={() => void handleDelete(period)}
                              title="Supprimer"
                              type="button"
                            >
                              <Trash2 className="size-5" />
                            </button>
                          </>
                        )}
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </div>

      {isOpen && (
        <FormModal
          title="Nouvelle période de paie"
          subtitle="Déclarez le mois au format AAAA-MM avant d'y générer des lignes."
          onClose={() => setIsOpen(false)}
        >
          <form className="grid gap-md" onSubmit={submit}>
            <label className="flex flex-col gap-xs">
              <span>Période (AAAA-MM)</span>
              <input
                className={inputClass}
                maxLength={7}
                pattern="\d{4}-(0[1-9]|1[0-2])"
                placeholder="2026-11"
                required
                value={formPeriod}
                onChange={(event) => setFormPeriod(event.target.value)}
              />
            </label>
            {formError && (
              <div className="rounded-lg bg-error-container/30 px-md py-sm text-body-md text-on-error-container">
                {formError}
              </div>
            )}
            <div className="flex justify-end gap-sm">
              <button
                className="rounded-full bg-surface-container-high px-lg py-sm text-label-md text-on-surface"
                onClick={() => setIsOpen(false)}
                type="button"
              >
                Annuler
              </button>
              <button className="rounded-full bg-primary px-lg py-sm text-on-primary" type="submit">
                Créer la période
              </button>
            </div>
          </form>
        </FormModal>
      )}
    </section>
  );
}

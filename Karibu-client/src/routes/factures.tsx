import { createFileRoute } from "@tanstack/react-router";
import { useEffect, useMemo, useState } from "react";
import { AdminLayout } from "@/components/AdminLayout";
import { useSafeInvoice, useSafeInvoiceLines, useSafeInvoices } from "@/api/hooks/safe-hooks";
import { usePayInvoice } from "@/api/hooks/mutations";
import type { Invoice } from "@/api/types";
import { X } from "lucide-react";

const PER_PAGE = 20;

type InvoiceStatus = "pending" | "paid" | "cancelled" | "overdue";

type UiInvoice = {
  id: string;
  number: string;
  issuedOn: string;
  dueOn: string;
  amountExclTax: number;
  amountInclTax: number;
  status: InvoiceStatus;
};

const STATUS_LABELS: Record<InvoiceStatus, string> = {
  pending: "En attente",
  paid: "Payée",
  cancelled: "Annulée",
  overdue: "Impayée",
};

const STATUS_BADGE: Record<InvoiceStatus, string> = {
  pending: "bg-tertiary-fixed/40 text-on-surface",
  paid: "bg-secondary-fixed/40 text-on-secondary-fixed",
  cancelled: "bg-surface-variant text-on-surface-variant",
  overdue: "bg-error-container text-on-error-container",
};

function toUiInvoice(api: Invoice | Record<string, unknown>): UiInvoice {
  const raw = api as Invoice & Record<string, unknown>;
  const status = String(raw.status ?? "pending");
  return {
    id: raw.id,
    number: typeof raw.number === "string" && raw.number ? raw.number : `FAC-${raw.id.slice(0, 8)}`,
    issuedOn: typeof raw["issued_on"] === "string" ? raw["issued_on"] : "",
    dueOn: typeof raw["due_on"] === "string" ? raw["due_on"] : "",
    amountExclTax: Number(raw["amount_excl_tax"] ?? raw.amount ?? 0),
    amountInclTax: Number(raw["amount_incl_tax"] ?? raw.amount ?? 0),
    status: (status in STATUS_LABELS ? status : "pending") as InvoiceStatus,
  };
}

function formatDate(isoDate: string): string {
  if (!isoDate) return "—";
  const date = new Date(isoDate);
  if (Number.isNaN(date.getTime())) return "—";
  const pad = (value: number) => String(value).padStart(2, "0");
  return `${pad(date.getDate())}/${pad(date.getMonth() + 1)}/${date.getFullYear()}`;
}

function formatEuros(amount: number): string {
  return (
    amount.toLocaleString("fr-FR", { minimumFractionDigits: 2, maximumFractionDigits: 2 }) + " €"
  );
}

export const Route = createFileRoute("/factures")({
  component: Factures,
  head: () => ({
    meta: [
      { title: "Factures — Karibu Dagoni" },
      {
        name: "description",
        content: "Factures de votre abonnement : historique, détail des lignes et paiement.",
      },
      { property: "og:title", content: "Factures — Karibu Dagoni" },
      {
        property: "og:description",
        content: "Factures de votre abonnement : historique, détail des lignes et paiement.",
      },
      { property: "og:url", content: "/factures" },
    ],
    links: [{ rel: "canonical", href: "/factures" }],
  }),
});

function Factures() {
  const [page, setPage] = useState(1);
  const [statusFilter, setStatusFilter] = useState("");
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [notice, setNotice] = useState("");

  const params = useMemo(() => {
    const query: Record<string, unknown> = { page, per_page: PER_PAGE };
    if (statusFilter) query["status"] = statusFilter;
    return query;
  }, [page, statusFilter]);

  const { data, status, isUsingFallback, error, execute } = useSafeInvoices(params);
  const payMutation = usePayInvoice();

  const paramsKey = JSON.stringify(params);
  useEffect(() => {
    void execute();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [paramsKey]);

  useEffect(() => {
    if (!notice) return;
    const timer = setTimeout(() => setNotice(""), 5000);
    return () => clearTimeout(timer);
  }, [notice]);

  const invoices = useMemo(() => (data?.data ?? []).map(toUiInvoice), [data]);
  const pagination = data?.pagination;
  const isLoading = status === "pending";

  const handlePay = async (invoice: UiInvoice) => {
    if (
      !window.confirm(
        `Enregistrer le paiement de la facture ${invoice.number} (${formatEuros(invoice.amountInclTax)} TTC) ?`,
      )
    ) {
      return;
    }
    try {
      await payMutation.execute(invoice.id, invoice.amountInclTax);
      setNotice(`La facture ${invoice.number} a été payée.`);
      setSelectedId(null);
      void execute();
    } catch (payError) {
      setNotice(
        payError instanceof Error ? payError.message : "Une erreur est survenue lors du paiement.",
      );
    }
  };

  return (
    <AdminLayout allowedRoles={["tenant_admin"]}>
      <div className="flex w-full flex-col">
        <div className="flex flex-col gap-lg px-xl py-lg">
          <div className="mb-sm flex items-end justify-between">
            <div className="flex flex-col gap-xs">
              <h1 className="font-display-lg text-display-lg leading-none text-on-background m-0 p-0">
                Factures
              </h1>
              <p className="font-body-lg text-body-lg text-on-surface-variant m-0 max-w-2xl p-0">
                Facturation de votre abonnement : historique, détail des lignes et paiement.
              </p>
            </div>
          </div>

          {isUsingFallback && (
            <div className="rounded-xl bg-warning-container p-md text-body-md text-on-warning-container">
              Mode démonstration : les données affichées sont temporaires car l'API n'est pas
              joignable.
            </div>
          )}

          {status === "error" && error && (
            <div className="rounded-xl bg-error-container/30 p-md text-body-md text-on-error-container">
              Impossible de charger les factures : {error.message}
            </div>
          )}

          {notice && (
            <div className="rounded-xl bg-secondary-fixed/30 p-md text-body-md text-on-surface">
              {notice}
            </div>
          )}

          <div className="flex flex-col rounded-xl bg-surface-container-lowest shadow-[0_4px_20px_rgba(0,0,0,0.02)]">
            <div className="flex flex-col justify-between gap-md border-b border-surface-container-highest p-md lg:flex-row lg:items-center">
              <span className="font-label-md text-label-md text-on-surface-variant">
                {pagination ? `${pagination.total} facture(s)` : "Factures"}
              </span>
              <select
                aria-label="Filtrer par statut"
                className="w-full rounded-lg bg-surface-container-high px-sm py-xs font-label-md text-label-md text-on-surface outline-none md:w-auto"
                value={statusFilter}
                onChange={(event) => {
                  setPage(1);
                  setStatusFilter(event.target.value);
                }}
              >
                <option value="">Tous les statuts</option>
                <option value="pending">En attente</option>
                <option value="paid">Payées</option>
                <option value="overdue">Impayées</option>
                <option value="cancelled">Annulées</option>
              </select>
            </div>

            <div className="overflow-x-auto">
              {isLoading ? (
                <div className="flex min-h-[12rem] items-center justify-center text-on-surface-variant">
                  Chargement des factures…
                </div>
              ) : invoices.length === 0 ? (
                <div className="flex min-h-[12rem] items-center justify-center text-on-surface-variant">
                  Aucune facture à afficher.
                </div>
              ) : (
                <table className="w-full text-left">
                  <thead>
                    <tr className="border-b border-surface-container-highest">
                      <th className="px-md py-md font-label-md text-label-md text-on-surface-variant">
                        Numéro
                      </th>
                      <th className="px-md py-md font-label-md text-label-md text-on-surface-variant">
                        Émission
                      </th>
                      <th className="px-md py-md font-label-md text-label-md text-on-surface-variant">
                        Échéance
                      </th>
                      <th className="px-md py-md text-right font-label-md text-label-md text-on-surface-variant">
                        Montant TTC
                      </th>
                      <th className="px-md py-md font-label-md text-label-md text-on-surface-variant">
                        Statut
                      </th>
                      <th className="px-md py-md text-right font-label-md text-label-md text-on-surface-variant">
                        Actions
                      </th>
                    </tr>
                  </thead>
                  <tbody>
                    {invoices.map((invoice) => (
                      <tr
                        key={invoice.id}
                        className="border-b border-surface-container-high last:border-b-0"
                      >
                        <td className="px-md py-md font-body-md text-body-md text-on-surface">
                          {invoice.number}
                        </td>
                        <td className="px-md py-md font-body-md text-body-md text-on-surface-variant">
                          {formatDate(invoice.issuedOn)}
                        </td>
                        <td className="px-md py-md font-body-md text-body-md text-on-surface-variant">
                          {formatDate(invoice.dueOn)}
                        </td>
                        <td className="px-md py-md text-right font-body-md text-body-md text-on-surface">
                          {formatEuros(invoice.amountInclTax)}
                        </td>
                        <td className="px-md py-md">
                          <span
                            className={`rounded-full px-sm py-xs font-caption text-caption ${STATUS_BADGE[invoice.status]}`}
                          >
                            {STATUS_LABELS[invoice.status]}
                          </span>
                        </td>
                        <td className="px-md py-md text-right">
                          <button
                            className="rounded-full px-sm py-xs font-label-md text-label-md text-primary hover:bg-primary/10"
                            onClick={() => setSelectedId(invoice.id)}
                            type="button"
                          >
                            Détail
                          </button>
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              )}
            </div>

            {pagination && pagination.last_page > 1 && (
              <div className="flex items-center justify-between border-t border-surface-container-highest p-md">
                <button
                  className="rounded-full px-sm py-xs font-label-md text-label-md text-on-surface-variant hover:bg-surface-container-high disabled:opacity-40"
                  disabled={page <= 1}
                  onClick={() => setPage((current) => current - 1)}
                  type="button"
                >
                  ← Précédent
                </button>
                <span className="font-caption text-caption text-on-surface-variant">
                  Page {pagination.current_page} / {pagination.last_page}
                </span>
                <button
                  className="rounded-full px-sm py-xs font-label-md text-label-md text-on-surface-variant hover:bg-surface-container-high disabled:opacity-40"
                  disabled={page >= pagination.last_page}
                  onClick={() => setPage((current) => current + 1)}
                  type="button"
                >
                  Suivant →
                </button>
              </div>
            )}
          </div>
        </div>
      </div>

      {selectedId && (
        <InvoiceDetail
          invoiceId={selectedId}
          onClose={() => setSelectedId(null)}
          onPay={handlePay}
          isPaying={payMutation.status === "pending"}
        />
      )}
    </AdminLayout>
  );
}

function InvoiceDetail({
  invoiceId,
  onClose,
  onPay,
  isPaying,
}: {
  invoiceId: string;
  onClose: () => void;
  onPay: (invoice: UiInvoice) => void;
  isPaying: boolean;
}) {
  const { data, status } = useSafeInvoice(invoiceId);
  const { data: linesData } = useSafeInvoiceLines(invoiceId);
  const invoice = useMemo(() => (data ? toUiInvoice(data) : null), [data]);
  const lines = useMemo(() => linesData?.data ?? [], [linesData]);

  return (
    <div className="fixed inset-0 z-[60] flex items-center justify-center bg-on-surface/50 px-md py-lg backdrop-blur-sm">
      <div className="flex max-h-full w-full max-w-2xl flex-col rounded-3xl border border-glass-border-strong bg-glass-strong p-lg shadow-2xl backdrop-blur-[40px]">
        <div className="mb-md flex items-start justify-between">
          <div>
            <h2 className="font-headline-md text-headline-md text-on-surface m-0">
              Facture {invoice?.number ?? "…"}
            </h2>
            {invoice && (
              <p className="font-body-md text-body-md text-on-surface-variant m-0">
                Émise le {formatDate(invoice.issuedOn)} · échéance le {formatDate(invoice.dueOn)}
              </p>
            )}
          </div>
          <button
            aria-label="Fermer le détail"
            className="rounded-full p-xs text-on-surface-variant hover:bg-surface-container-high"
            onClick={onClose}
            type="button"
          >
            <X className="size-5" />
          </button>
        </div>

        {status === "pending" || !invoice ? (
          <div className="flex min-h-[8rem] items-center justify-center text-on-surface-variant">
            Chargement…
          </div>
        ) : (
          <>
            <div className="overflow-x-auto">
              <table className="w-full text-left">
                <thead>
                  <tr className="border-b border-surface-container-highest">
                    <th className="px-sm py-sm font-label-md text-label-md text-on-surface-variant">
                      Libellé
                    </th>
                    <th className="px-sm py-sm text-right font-label-md text-label-md text-on-surface-variant">
                      Qté
                    </th>
                    <th className="px-sm py-sm text-right font-label-md text-label-md text-on-surface-variant">
                      Montant
                    </th>
                  </tr>
                </thead>
                <tbody>
                  {lines.length === 0 ? (
                    <tr>
                      <td
                        className="px-sm py-sm font-body-md text-body-md text-on-surface-variant"
                        colSpan={3}
                      >
                        Aucune ligne détaillée.
                      </td>
                    </tr>
                  ) : (
                    lines.map((line) => (
                      <tr key={line.id} className="border-b border-surface-container-high">
                        <td className="px-sm py-sm font-body-md text-body-md text-on-surface">
                          {line.description}
                        </td>
                        <td className="px-sm py-sm text-right font-body-md text-body-md text-on-surface-variant">
                          {line.quantity}
                        </td>
                        <td className="px-sm py-sm text-right font-body-md text-body-md text-on-surface">
                          {formatEuros(Number(line.amount ?? 0))}
                        </td>
                      </tr>
                    ))
                  )}
                </tbody>
              </table>
            </div>

            <div className="mt-md flex flex-col items-end gap-xs">
              <span className="font-body-md text-body-md text-on-surface-variant">
                Total HT : {formatEuros(invoice.amountExclTax)}
              </span>
              <span className="font-headline-md text-headline-md text-on-surface">
                Total TTC : {formatEuros(invoice.amountInclTax)}
              </span>
            </div>

            <div className="mt-lg flex justify-end gap-sm">
              <button
                className="rounded-full px-md py-sm font-label-md text-label-md text-on-surface hover:bg-surface-container-high"
                onClick={onClose}
                type="button"
              >
                Fermer
              </button>
              {invoice.status === "pending" && (
                <button
                  className="rounded-full bg-primary px-lg py-sm font-label-md text-label-md text-on-primary hover:bg-primary-container disabled:opacity-50"
                  disabled={isPaying}
                  onClick={() => onPay(invoice)}
                  type="button"
                >
                  {isPaying ? "Paiement…" : "Payer la facture"}
                </button>
              )}
            </div>
          </>
        )}
      </div>
    </div>
  );
}

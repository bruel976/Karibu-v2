/**
 * Safe API Hooks
 * Les hooks exposent les pannes API comme des erreurs explicites (status
 * "error") : aucune donnée de démo n'est servie silencieusement en mode réel.
 * Les mocks ne sont servis que par le mode démonstration explicite
 * (VITE_ENABLE_MOCK_AUTH=true, voir ../config).
 */

import { useEffect, useState } from "react";
import { useKaribuApi } from "../react-provider";
import { isMockAuthEnabled } from "../config";
import { fallbackManager } from "../utils/fallback";
import {
  createMockPaginatedResponse,
  MOCK_ME,
  MOCK_PERMISSIONS,
  MOCK_PLANS,
  MOCK_PUBLIC_PLANS,
  MOCK_POINTAGES,
  MOCK_INVOICES,
  MOCK_INVOICE_LINES,
  MOCK_TEAM_MEMBERS,
  MOCK_BENEFICIARIES,
  MOCK_INVITATIONS,
  MOCK_PAYROLL_ITEMS,
  MOCK_PAYROLL_PERIODS,
  MOCK_PAYROLL_MAPPINGS,
  MOCK_PAYROLL_PROFILES,
  MOCK_PAYROLL_LINES,
  MOCK_PAYROLL_FILES,
  MOCK_PAYROLL_ALLOCATION,
  MOCK_WEBHOOKS,
  MOCK_WEBHOOK_DELIVERIES,
  MOCK_REPORTS,
  MOCK_TENANT_DASHBOARD,
  MOCK_TENANT_SETTINGS,
  MOCK_PLATFORM_DASHBOARD,
  MOCK_MRR_ANALYTICS,
  MOCK_PLAN_DISTRIBUTION,
  MOCK_SUBSCRIPTIONS,
  MOCK_TENANT,
  MOCK_AUDIT_LOGS,
} from "../mock";

interface SafeAsyncState<T> {
  data: T | null;
  status: "idle" | "pending" | "success" | "error";
  error: Error | null;
  isUsingFallback: boolean;
}

/**
 * Generic safe async hook with fallback
 */
function useSafeAsync<T>(
  asyncFunction: () => Promise<T>,
  fallbackData: T,
  endpoint: string,
  immediate = true,
): SafeAsyncState<T> & { execute: () => Promise<T | null> } {
  const [state, setState] = useState<SafeAsyncState<T>>({
    data: null,
    status: "idle",
    error: null,
    isUsingFallback: false,
  });

  const execute = async () => {
    // Mode mock : aucun appel réseau, les données de démo sont servies
    // directement (la bannière « Mode démonstration » reste affichée).
    if (isMockAuthEnabled()) {
      setState({ data: fallbackData, status: "success", error: null, isUsingFallback: true });
      return fallbackData;
    }

    setState({ data: null, status: "pending", error: null, isUsingFallback: false });

    try {
      const response = await asyncFunction();
      setState({
        data: response,
        status: "success",
        error: null,
        isUsingFallback: false,
      });
      return response;
    } catch (error) {
      const err = error instanceof Error ? error : new Error(String(error));

      // Mode réel : la panne API est exposée comme une erreur explicite.
      // Aucune donnée de démo n'est servie à la place — un dashboard fictif
      // laisserait prendre des décisions sur de faux chiffres. Les mocks ne
      // sont servis que par le mode démonstration (isMockAuthEnabled).
      fallbackManager.registerApiError(endpoint, err);

      setState({
        data: null,
        status: "error",
        error: err,
        isUsingFallback: false,
      });

      return null;
    }
  };

  useEffect(() => {
    if (immediate) {
      execute();
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [immediate]);

  return { ...state, execute };
}

/**
 * Safe version of useCurrentUser with fallback
 */
export function useSafeCurrentUser() {
  const karibuApi = useKaribuApi();
  return useSafeAsync(() => karibuApi.auth.getCurrentUser(), MOCK_ME, "/auth/me");
}

/**
 * Safe version of usePermissions with fallback
 */
export function useSafePermissions() {
  const karibuApi = useKaribuApi();
  return useSafeAsync(() => karibuApi.auth.getPermissions(), MOCK_PERMISSIONS, "/auth/permissions");
}

/**
 * Safe version of useInvoices with fallback
 */
export function useSafeInvoices(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  const page = Number(params?.["page"]) || 1;
  const perPage = Number(params?.["per_page"]) || 20;

  return useSafeAsync(
    () => karibuApi.invoices.listInvoices(params),
    createMockPaginatedResponse(MOCK_INVOICES, page, perPage),
    "/invoices",
  );
}

/**
 * Safe version of useInvoice with fallback
 */
export function useSafeInvoice(invoiceId: string) {
  const karibuApi = useKaribuApi();
  const mockInvoice = MOCK_INVOICES.find((inv) => inv.id === invoiceId) || MOCK_INVOICES[0];

  return useSafeAsync(
    () => karibuApi.invoices.getInvoice(invoiceId),
    mockInvoice,
    `/invoices/${invoiceId}`,
    !!invoiceId,
  );
}

/**
 * Safe version of useInvoiceLines with fallback
 */
export function useSafeInvoiceLines(invoiceId: string) {
  const karibuApi = useKaribuApi();
  const page = 1;
  const perPage = 20;

  return useSafeAsync(
    () => karibuApi.invoices.getInvoiceLines(invoiceId),
    createMockPaginatedResponse(MOCK_INVOICE_LINES, page, perPage),
    `/invoices/${invoiceId}/lines`,
    !!invoiceId,
  );
}

/**
 * Safe version of usePointages with fallback
 */
export function useSafePointages(params?: Record<string, unknown>, immediate = true) {
  const karibuApi = useKaribuApi();
  const page = Number(params?.["page"]) || 1;
  const perPage = Number(params?.["per_page"]) || 20;

  return useSafeAsync(
    () => karibuApi.pointages.listPointages(params),
    createMockPaginatedResponse(MOCK_POINTAGES, page, perPage),
    "/pointages",
    immediate,
  );
}

/**
 * Safe version of useMyPointages with fallback
 */
export function useSafeMyPointages(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  const page = Number(params?.["page"]) || 1;
  const perPage = Number(params?.["per_page"]) || 20;

  return useSafeAsync(
    () => karibuApi.pointages.getMyPointages(params),
    createMockPaginatedResponse(MOCK_POINTAGES, page, perPage),
    "/pointages/mine",
  );
}

/**
 * Safe version of usePlans with fallback
 */
export function useSafePlans(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  const page = Number(params?.["page"]) || 1;
  const perPage = Number(params?.["per_page"]) || 20;

  return useSafeAsync(
    () => karibuApi.plans.listPlans(params),
    createMockPaginatedResponse(MOCK_PLANS, page, perPage),
    "/plans",
  );
}

/**
 * Grille publique des forfaits pour la landing page : sans authentification,
 * avec repli sur les forfaits de démonstration si l'API est injoignable.
 */
export function useSafePublicPlans() {
  const karibuApi = useKaribuApi();
  return useSafeAsync(() => karibuApi.plans.getPublicPlans(), MOCK_PUBLIC_PLANS, "/plans/public");
}

/**
 * Safe version of useTeamMembers with fallback
 */
export function useSafeTeamMembers(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  const page = Number(params?.["page"]) || 1;
  const perPage = Number(params?.["per_page"]) || 20;

  return useSafeAsync(
    () => karibuApi.team.listTeamMembers(params),
    createMockPaginatedResponse(MOCK_TEAM_MEMBERS, page, perPage),
    "/tenant/team",
  );
}

/**
 * Safe version of useBeneficiaries with fallback
 */
export function useSafeBeneficiaries(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  const page = Number(params?.["page"]) || 1;
  const perPage = Number(params?.["per_page"]) || 20;

  return useSafeAsync(
    () => karibuApi.team.listBeneficiaries(params),
    createMockPaginatedResponse(MOCK_BENEFICIARIES, page, perPage),
    "/tenant/beneficiaries",
  );
}

/**
 * Safe version of useInvitations with fallback
 */
export function useSafeInvitations(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  const page = Number(params?.["page"]) || 1;
  const perPage = Number(params?.["per_page"]) || 20;

  return useSafeAsync(
    () => karibuApi.team.listInvitations(params),
    createMockPaginatedResponse(MOCK_INVITATIONS, page, perPage),
    "/tenant/invitations",
  );
}

/**
 * Safe version of usePayrollItems with fallback
 */
export function useSafePayrollItems(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  const page = Number(params?.["page"]) || 1;
  const perPage = Number(params?.["per_page"]) || 20;

  return useSafeAsync(
    () => karibuApi.payroll.listPayrollItems(params),
    createMockPaginatedResponse(MOCK_PAYROLL_ITEMS, page, perPage),
    "/tenant/payroll/items",
  );
}

/**
 * Safe version of usePayrollPeriods with fallback
 */
export function useSafePayrollPeriods(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  const page = Number(params?.["page"]) || 1;
  const perPage = Number(params?.["per_page"]) || 20;

  return useSafeAsync(
    () => karibuApi.payroll.listPayrollPeriods(params),
    createMockPaginatedResponse(MOCK_PAYROLL_PERIODS, page, perPage),
    "/tenant/payroll/periods",
  );
}

/**
 * Safe version of usePayrollMappings with fallback
 */
export function useSafePayrollMappings(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  const page = Number(params?.["page"]) || 1;
  const perPage = Number(params?.["per_page"]) || 20;

  return useSafeAsync(
    () => karibuApi.payroll.listPayrollMappings(params),
    createMockPaginatedResponse(MOCK_PAYROLL_MAPPINGS, page, perPage),
    "/tenant/payroll/mappings",
  );
}

/**
 * Safe version of usePayrollProfiles with fallback
 */
export function useSafePayrollProfiles(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  const page = Number(params?.["page"]) || 1;
  const perPage = Number(params?.["per_page"]) || 20;

  return useSafeAsync(
    () => karibuApi.payroll.listPayrollProfiles(params),
    createMockPaginatedResponse(MOCK_PAYROLL_PROFILES, page, perPage),
    "/tenant/payroll/profiles",
  );
}

/**
 * Safe version of usePayrollLines with fallback
 */
export function useSafePayrollLines(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  const page = Number(params?.["page"]) || 1;
  const perPage = Number(params?.["per_page"]) || 20;

  return useSafeAsync(
    () => karibuApi.payroll.listPayrollLines(params),
    createMockPaginatedResponse(MOCK_PAYROLL_LINES, page, perPage),
    "/tenant/payroll/lines",
  );
}

/**
 * Safe version of usePayrollFiles with fallback
 */
export function useSafePayrollFiles(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  const page = Number(params?.["page"]) || 1;
  const perPage = Number(params?.["per_page"]) || 20;

  return useSafeAsync(
    () => karibuApi.payroll.listPayrollFiles(params),
    createMockPaginatedResponse(MOCK_PAYROLL_FILES, page, perPage),
    "/tenant/payroll-files",
  );
}

/**
 * Aperçu de la ventilation d'une période. Ne se déclenche pas tout seul :
 * la page appelle `execute()` quand l'utilisateur demande l'aperçu.
 */
export function useSafePayrollAllocationPreview(period: string, employeeId?: string) {
  const karibuApi = useKaribuApi();

  return useSafeAsync(
    () =>
      karibuApi.payroll.previewPayrollAllocation({
        period,
        ...(employeeId ? { employee_id: employeeId } : {}),
      }),
    MOCK_PAYROLL_ALLOCATION,
    "/tenant/payroll/allocation",
    false,
  );
}

/**
 * Safe version of useWebhooks with fallback
 */
export function useSafeWebhooks(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  const page = Number(params?.["page"]) || 1;
  const perPage = Number(params?.["per_page"]) || 20;

  return useSafeAsync(
    () => karibuApi.webhooks.listWebhooks(params),
    createMockPaginatedResponse(MOCK_WEBHOOKS, page, perPage),
    "/tenant/webhooks",
  );
}

/**
 * Journal de livraison d'un webhook. Ne se déclenche pas tout seul :
 * la page appelle `execute()` quand l'utilisateur ouvre le journal.
 */
export function useSafeWebhookDeliveries(webhookId: string) {
  const karibuApi = useKaribuApi();
  const page = 1;
  const perPage = 50;

  return useSafeAsync(
    () => karibuApi.webhooks.listWebhookDeliveries(webhookId, { page, per_page: perPage }),
    createMockPaginatedResponse(MOCK_WEBHOOK_DELIVERIES, page, perPage),
    `/tenant/webhooks/${webhookId}/deliveries`,
    !!webhookId,
  );
}

/**
 * Safe version of useReports with fallback
 */
export function useSafeReports(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();

  return useSafeAsync(() => karibuApi.reports.listReports(params), MOCK_REPORTS, "/tenant/reports");
}

/**
 * Safe version of useTenantDashboard with fallback
 */
export function useSafeTenantDashboard() {
  const karibuApi = useKaribuApi();

  return useSafeAsync(
    () => karibuApi.tenants.getTenantDashboard(),
    MOCK_TENANT_DASHBOARD,
    "/tenant/dashboard",
  );
}

/**
 * Safe version of useTenantSettings with fallback
 */
export function useSafeTenantSettings() {
  const karibuApi = useKaribuApi();

  return useSafeAsync(
    () => karibuApi.tenants.getTenantSettings(),
    MOCK_TENANT_SETTINGS,
    "/tenant/settings",
  );
}

/**
 * Safe version of admin dashboard with fallback
 */
export function useSafeAdminDashboard() {
  const karibuApi = useKaribuApi();

  return useSafeAsync(
    () => karibuApi.admin.getPlatformDashboard(),
    MOCK_PLATFORM_DASHBOARD,
    "/admin/dashboard",
  );
}

/**
 * Safe version of MRR analytics with fallback
 */
export function useSafeMRRAnalytics(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();

  return useSafeAsync(
    () => karibuApi.admin.getMRRAnalytics(params),
    MOCK_MRR_ANALYTICS,
    "/admin/analytics/mrr",
  );
}

/**
 * Safe version of plan distribution analytics with fallback
 */
export function useSafePlanDistribution(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();

  return useSafeAsync(
    () => karibuApi.admin.getPlanDistribution(params),
    MOCK_PLAN_DISTRIBUTION,
    "/admin/analytics/plan-distribution",
  );
}

/**
 * Safe version of admin tenants list with fallback
 */
export function useSafeAdminTenants(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  const page = Number(params?.["page"]) || 1;
  const perPage = Number(params?.["per_page"]) || 20;

  return useSafeAsync(
    () => karibuApi.admin.listTenants(params),
    createMockPaginatedResponse([MOCK_TENANT], page, perPage),
    "/admin/tenants",
  );
}

/**
 * Safe version of admin subscriptions list with fallback
 */
export function useSafeAdminSubscriptions(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  const page = Number(params?.["page"]) || 1;
  const perPage = Number(params?.["per_page"]) || 20;

  return useSafeAsync(
    () => karibuApi.admin.listSubscriptions(params),
    createMockPaginatedResponse(MOCK_SUBSCRIPTIONS, page, perPage),
    "/admin/subscriptions",
  );
}

/**
 * Safe version of admin audit logs list with fallback
 */
export function useSafeAuditLogs(params?: Record<string, unknown>, immediate = true) {
  const karibuApi = useKaribuApi();
  const page = Number(params?.["page"]) || 1;
  const perPage = Number(params?.["per_page"]) || 25;

  return useSafeAsync(
    () => karibuApi.admin.listAuditLogs(params),
    createMockPaginatedResponse(MOCK_AUDIT_LOGS, page, perPage),
    "/admin/audit",
    immediate,
  );
}

/**
 * Safe version of a single audit log entry with fallback
 */
export function useSafeAuditLog(auditId: string) {
  const karibuApi = useKaribuApi();
  const mockEntry = MOCK_AUDIT_LOGS.find((entry) => entry.id === auditId) || MOCK_AUDIT_LOGS[0];

  return useSafeAsync(
    () => karibuApi.admin.getAuditLog(auditId),
    mockEntry,
    `/admin/audit/${auditId}`,
    !!auditId,
  );
}

/**
 * Fallback status notification component
 */
export function useFallbackStatus() {
  const [isUsingFallback, setIsUsingFallback] = useState(false);
  const [message, setMessage] = useState<string | null>(null);

  useEffect(() => {
    const notify = (notification: { type: string; message: string }) => {
      if (notification.type !== "error") {
        setIsUsingFallback(true);
      }
      setMessage(notification.message);

      // Auto-hide after 5 seconds
      setTimeout(() => setMessage(null), 5000);
    };

    const unsubscribeFallback = fallbackManager.setOnFallback(notify);
    const unsubscribeError = fallbackManager.setOnError(notify);

    return () => {
      unsubscribeFallback();
      unsubscribeError();
    };
  }, []);

  return {
    isUsingFallback,
    message,
    clearMessage: () => setMessage(null),
  };
}

/**
 * Get current fallback status
 */
export function useIsFallbackMode(): boolean {
  const [isFallback, setIsFallback] = useState(false);

  useEffect(() => {
    setIsFallback(fallbackManager.isUsingFallback());

    const unsubscribe = fallbackManager.setOnFallback(() => {
      setIsFallback(true);
    });

    return unsubscribe;
  }, []);

  return isFallback;
}

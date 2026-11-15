import { useEffect, useState } from "react";
import { User, Invoice, Pointage } from "./types";
import { useKaribuApi } from "./react-provider";

/**
 * React Hooks for common API operations
 * These hooks handle loading states, errors, and data caching
 */

// Generic hook for async operations
function useAsync<T>(asyncFunction: () => Promise<T>, immediate = true) {
  const [status, setStatus] = useState<"idle" | "pending" | "success" | "error">("idle");
  const [data, setData] = useState<T | null>(null);
  const [error, setError] = useState<Error | null>(null);

  const execute = async () => {
    setStatus("pending");
    setData(null);
    setError(null);

    try {
      const response = await asyncFunction();
      setData(response);
      setStatus("success");
      return response;
    } catch (error) {
      setError(error instanceof Error ? error : new Error(String(error)));
      setStatus("error");
      throw error;
    }
  };

  useEffect(() => {
    if (immediate) {
      execute();
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [immediate]);

  return { execute, status, data, error };
}

/**
 * Hook to get current user
 *
 * Usage:
 * ```tsx
 * function Profile() {
 *   const { data: user, status } = useCurrentUser();
 *
 *   if (status === 'pending') return <div>Loading...</div>;
 *   if (!user) return <div>Not logged in</div>;
 *
 *   return <h1>Hello, {user.name}</h1>;
 * }
 * ```
 */
export function useCurrentUser() {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.auth.getCurrentUser(), true);
}

/**
 * Hook to get user permissions
 */
export function usePermissions() {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.auth.getPermissions(), true);
}

/**
 * Hook to list invoices with pagination
 *
 * Usage:
 * ```tsx
 * function InvoiceList() {
 *   const { data: response, status } = useInvoices({ page: 1, per_page: 10 });
 *
 *   if (status === 'pending') return <div>Loading...</div>;
 *
 *   return (
 *     <div>
 *       {response?.data.map(invoice => (
 *         <InvoiceCard key={invoice.id} invoice={invoice} />
 *       ))}
 *     </div>
 *   );
 * }
 * ```
 */
export function useInvoices(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.invoices.listInvoices(params), true);
}

/**
 * Hook to get a specific invoice
 */
export function useInvoice(invoiceId: string) {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.invoices.getInvoice(invoiceId), !!invoiceId);
}

/**
 * Hook to get invoice lines
 */
export function useInvoiceLines(invoiceId: string) {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.invoices.getInvoiceLines(invoiceId), !!invoiceId);
}

/**
 * Hook to list team members
 */
export function useTeamMembers(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.team.listTeamMembers(params), true);
}

/**
 * Hook to list payroll items
 */
export function usePayrollItems(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.payroll.listPayrollItems(params), true);
}

/**
 * Hook to list payroll periods
 */
export function usePayrollPeriods(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.payroll.listPayrollPeriods(params), true);
}

/**
 * Hook to list pointages
 */
export function usePointages(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.pointages.listPointages(params), true);
}

/**
 * Hook to get user's pointages
 */
export function useMyPointages(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.pointages.getMyPointages(params), true);
}

/**
 * Hook to list plans
 */
export function usePlans(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.plans.listPlans(params), true);
}

/**
 * Hook to get public plans (no auth required)
 */
export function usePublicPlans() {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.plans.getPublicPlans(), true);
}

/**
 * Hook to list webhooks
 */
export function useWebhooks(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.webhooks.listWebhooks(params), true);
}

/**
 * Hook to list reports
 */
export function useReports(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.reports.listReports(params), true);
}

/**
 * Hook to get tenant dashboard
 */
export function useTenantDashboard() {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.tenants.getTenantDashboard(), true);
}

/**
 * Hook to get tenant settings
 */
export function useTenantSettings() {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.tenants.getTenantSettings(), true);
}

/**
 * Hook to get beneficiaries
 */
export function useBeneficiaries(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.team.listBeneficiaries(params), true);
}

/**
 * Hook to get invitations
 */
export function useInvitations(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.team.listInvitations(params), true);
}

/**
 * Hook for recording attendance
 *
 * Usage:
 * ```tsx
 * function AttendanceButton() {
 *   const { execute: recordArrival, status } = useRecordArrival();
 *
 *   return (
 *     <button
 *       onClick={recordArrival}
 *       disabled={status === 'pending'}
 *     >
 *       {status === 'pending' ? 'Recording...' : 'Record Arrival'}
 *     </button>
 *   );
 * }
 * ```
 */
export function useRecordArrival() {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.pointages.recordArrival(), false);
}

/**
 * Hook for recording departure
 */
export function useRecordDeparture() {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.pointages.recordDeparture(), false);
}

/**
 * Hook for login
 *
 * Usage:
 * ```tsx
 * function LoginForm() {
 *   const { execute: login, status } = useLogin();
 *
 *   const handleSubmit = async (email, password) => {
 *     try {
 *       const result = await login(email, password);
 *       localStorage.setItem('access_token', result.access_token);
 *     } catch (error) {
 *       console.error('Login failed:', error);
 *     }
 *   };
 * }
 * ```
 */
export function useLogin() {
  const karibuApi = useKaribuApi();

  return {
    execute: (email: string, password: string) => karibuApi.auth.login({ email, password }),
    status: "idle" as const,
    data: null,
    error: null,
  };
}

/**
 * Hook for logout
 */
export function useLogout() {
  const karibuApi = useKaribuApi();

  return {
    execute: () => karibuApi.auth.logout(),
    status: "idle" as const,
    data: null,
    error: null,
  };
}

/**
 * Hook for paying invoice
 *
 * Usage:
 * ```tsx
 * function PaymentForm({ invoiceId }) {
 *   const { execute: payInvoice, status } = usePayInvoice();
 *
 *   const handlePayment = async (amount) => {
 *     try {
 *       await payInvoice(invoiceId, { amount });
 *       alert('Payment successful!');
 *     } catch (error) {
 *       alert('Payment failed');
 *     }
 *   };
 * }
 * ```
 */
export function usePayInvoice() {
  const karibuApi = useKaribuApi();

  return {
    execute: (invoiceId: string, request: { amount: number; payment_method?: string }) =>
      karibuApi.invoices.payInvoice(invoiceId, request),
    status: "idle" as const,
    data: null,
    error: null,
  };
}

/**
 * Hook for uploading logo
 */
export function useUploadLogo() {
  const karibuApi = useKaribuApi();

  return {
    execute: (file: File) => karibuApi.tenants.uploadTenantLogo(file),
    status: "idle" as const,
    data: null,
    error: null,
  };
}

/**
 * Hook for generating report
 */
export function useGenerateReport() {
  const karibuApi = useKaribuApi();

  return {
    execute: (reportType: string, options?: Record<string, unknown>) =>
      karibuApi.reports.generateReport(reportType, options),
    status: "idle" as const,
    data: null,
    error: null,
  };
}

/**
 * Hook for admin dashboard
 */
export function useAdminDashboard() {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.admin.getPlatformDashboard(), true);
}

/**
 * Hook for listing admin tenants
 */
export function useAdminTenants(params?: Record<string, unknown>) {
  const karibuApi = useKaribuApi();
  return useAsync(() => karibuApi.admin.listTenants(params), true);
}

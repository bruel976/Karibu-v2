import { createApiClient, ApiClient } from "./utils/client";
import { AuthService } from "./services/auth.service";
import { GdprService } from "./services/gdpr.service";
import { PlanService } from "./services/plan.service";
import { PointageService } from "./services/pointage.service";
import { InvoiceService } from "./services/invoice.service";
import { TenantService } from "./services/tenant.service";
import { PayrollService } from "./services/payroll.service";
import { TeamService } from "./services/team.service";
import { WebhookService } from "./services/webhook.service";
import { ReportService } from "./services/report.service";
import { AdminService } from "./services/admin.service";

interface ApiManagerConfig {
  baseURL: string;
  timeout?: number | undefined;
  getToken?: (() => string | null) | undefined;
  onTokenExpired?: (() => void) | undefined;
}

export class KaribuApiManager {
  private client: ApiClient;

  public auth: AuthService;
  public gdpr: GdprService;
  public plans: PlanService;
  public pointages: PointageService;
  public invoices: InvoiceService;
  public tenants: TenantService;
  public payroll: PayrollService;
  public team: TeamService;
  public webhooks: WebhookService;
  public reports: ReportService;
  public admin: AdminService;

  constructor(config: ApiManagerConfig) {
    this.client = createApiClient(config);

    this.auth = new AuthService(this.client);
    this.gdpr = new GdprService(this.client);
    this.plans = new PlanService(this.client);
    this.pointages = new PointageService(this.client);
    this.invoices = new InvoiceService(this.client);
    this.tenants = new TenantService(this.client);
    this.payroll = new PayrollService(this.client);
    this.team = new TeamService(this.client);
    this.webhooks = new WebhookService(this.client);
    this.reports = new ReportService(this.client);
    this.admin = new AdminService(this.client);
  }

  getClient(): ApiClient {
    return this.client;
  }
}

// Factory function to create API manager instance
export function createKaribuApi(config: ApiManagerConfig): KaribuApiManager {
  return new KaribuApiManager(config);
}

// Re-export all types and services for convenience
export * from "./types";
export { ApiClient };
export { ApiRequestError, composeValidationMessage, userMessageForError } from "./utils/errors";
export {
  AuthService,
  GdprService,
  PlanService,
  PointageService,
  InvoiceService,
  TenantService,
  PayrollService,
  TeamService,
  WebhookService,
  ReportService,
  AdminService,
};

// Re-export hooks (regular and safe versions)
export {
  // Safe hooks with automatic fallback
  useSafeCurrentUser,
  useSafePermissions,
  useSafeInvoices,
  useSafeInvoice,
  useSafeInvoiceLines,
  useSafePointages,
  useSafeMyPointages,
  useSafePlans,
  useSafeTeamMembers,
  useSafeBeneficiaries,
  useSafeInvitations,
  useSafePayrollItems,
  useSafePayrollPeriods,
  useSafeWebhooks,
  useSafeReports,
  useSafeTenantDashboard,
  useSafeTenantSettings,
  useSafeAdminDashboard,
  useSafeMRRAnalytics,
  useSafePlanDistribution,
  useSafeAdminSubscriptions,
  useSafeAuditLogs,
  useSafeAuditLog,
  useFallbackStatus,
  useIsFallbackMode,
} from "./hooks/safe-hooks";

// Re-export mock data
export { MOCK_DATA as mockData } from "./mock";

// Re-export mutation hooks
export * from "./hooks/mutations";

// Re-export fallback manager
export { fallbackManager } from "./utils/fallback";

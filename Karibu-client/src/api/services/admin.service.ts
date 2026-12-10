import { ApiClient } from "../utils/client";
import {
  PlatformDashboard,
  PlatformSettings,
  PlatformPublicSettings,
  PlatformSettingsUpdateRequest,
  TestEmailResult,
  Subscription,
  AuditLog,
  GdprRequest,
  AdminInvoice,
  AdminInvoiceLine,
  Tenant,
  TenantCreateRequest,
  TenantUpdateRequest,
  PaginatedResponse,
  User,
} from "../types";

export class AdminService {
  constructor(private client: ApiClient) {}

  // Dashboard & Analytics
  async getPlatformDashboard(): Promise<PlatformDashboard> {
    const response = await this.client.get<PlatformDashboard>("/admin/dashboard");
    return response;
  }

  async getMRRAnalytics(params?: Record<string, unknown>): Promise<Record<string, unknown>> {
    const response = await this.client.get<Record<string, unknown>>("/admin/analytics/mrr", {
      params,
    });
    return response;
  }

  async getPlanDistribution(params?: Record<string, unknown>): Promise<Record<string, unknown>> {
    const response = await this.client.get<Record<string, unknown>>(
      "/admin/analytics/plan-distribution",
      { params },
    );
    return response;
  }

  // Tenants Management
  async listTenants(params?: Record<string, unknown>): Promise<PaginatedResponse<Tenant>> {
    const response = await this.client.get<PaginatedResponse<Tenant>>("/admin/tenants", { params });
    return response;
  }

  async getTenant(tenantId: string): Promise<Tenant> {
    const response = await this.client.get<Tenant>(`/admin/tenants/${tenantId}`);
    return response;
  }

  async createTenant(request: TenantCreateRequest): Promise<Tenant> {
    const response = await this.client.post<Tenant>("/admin/tenants", request);
    return response;
  }

  async updateTenant(tenantId: string, request: TenantUpdateRequest): Promise<Tenant> {
    const response = await this.client.patch<Tenant>(`/admin/tenants/${tenantId}`, request);
    return response;
  }

  async deleteTenant(tenantId: string): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>(`/admin/tenants/${tenantId}`);
    return response;
  }

  /**
   * Annule la suppression d'un tenant (soft-delete réversible).
   */
  async restoreTenant(tenantId: string): Promise<Tenant> {
    const response = await this.client.post<Tenant>(`/admin/tenants/${tenantId}/restore`);
    return response;
  }

  /**
   * Purge RGPD : anonymise les données personnelles du tenant en gardant
   * les pièces comptables (factures, pointages, paie).
   */
  async anonymizeTenant(tenantId: string): Promise<Tenant> {
    const response = await this.client.post<Tenant>(`/admin/tenants/${tenantId}/anonymize`);
    return response;
  }

  async impersonateTenant(tenantId: string): Promise<{ access_token: string; user: User }> {
    const response = await this.client.post<{ access_token: string; user: User }>(
      `/admin/tenants/${tenantId}/impersonate`,
    );
    return response;
  }

  // Platform Options
  async listPlatformOptions(
    params?: Record<string, unknown>,
  ): Promise<PaginatedResponse<Record<string, unknown>>> {
    const response = await this.client.get<PaginatedResponse<Record<string, unknown>>>(
      "/admin/platform-options",
      { params },
    );
    return response;
  }

  async getPlatformOption(optionId: string): Promise<Record<string, unknown>> {
    const response = await this.client.get<Record<string, unknown>>(
      `/admin/platform-options/${optionId}`,
    );
    return response;
  }

  async createPlatformOption(option: Record<string, unknown>): Promise<Record<string, unknown>> {
    const response = await this.client.post<Record<string, unknown>>(
      "/admin/platform-options",
      option,
    );
    return response;
  }

  async updatePlatformOption(
    optionId: string,
    option: Record<string, unknown>,
  ): Promise<Record<string, unknown>> {
    const response = await this.client.patch<Record<string, unknown>>(
      `/admin/platform-options/${optionId}`,
      option,
    );
    return response;
  }

  async deletePlatformOption(optionId: string): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>(
      `/admin/platform-options/${optionId}`,
    );
    return response;
  }

  // Subscriptions
  async listSubscriptions(
    params?: Record<string, unknown>,
  ): Promise<PaginatedResponse<Record<string, unknown>>> {
    const response = await this.client.get<PaginatedResponse<Record<string, unknown>>>(
      "/admin/subscriptions",
      { params },
    );
    return response;
  }

  async getSubscription(subscriptionId: string): Promise<Record<string, unknown>> {
    const response = await this.client.get<Record<string, unknown>>(
      `/admin/subscriptions/${subscriptionId}`,
    );
    return response;
  }

  /**
   * Cycle de vie de l'abonnement courant d'un tenant. Le pilotage se fait par
   * tenant (et non par identifiant d'abonnement) : c'est le tenant que
   * l'exploitant connaît, et son abonnement courant qui bouge.
   */
  async changeTenantPlan(tenantId: string, planId: string): Promise<Record<string, unknown>> {
    const response = await this.client.patch<Record<string, unknown>>(
      `/admin/subscriptions/tenant/${tenantId}/plan`,
      { plan_id: planId },
    );
    return response;
  }

  async renewTenantSubscription(tenantId: string, days: number): Promise<Record<string, unknown>> {
    const response = await this.client.patch<Record<string, unknown>>(
      `/admin/subscriptions/tenant/${tenantId}/renew`,
      { days },
    );
    return response;
  }

  async suspendTenantSubscription(tenantId: string): Promise<Record<string, unknown>> {
    const response = await this.client.patch<Record<string, unknown>>(
      `/admin/subscriptions/tenant/${tenantId}/suspend`,
    );
    return response;
  }

  async reactivateTenantSubscription(tenantId: string): Promise<Record<string, unknown>> {
    const response = await this.client.patch<Record<string, unknown>>(
      `/admin/subscriptions/tenant/${tenantId}/reactivate`,
    );
    return response;
  }

  async createSubscription(
    subscription: Record<string, unknown>,
  ): Promise<Record<string, unknown>> {
    const response = await this.client.post<Record<string, unknown>>(
      "/admin/subscriptions",
      subscription,
    );
    return response;
  }

  async updateSubscription(
    subscriptionId: string,
    subscription: Record<string, unknown>,
  ): Promise<Record<string, unknown>> {
    const response = await this.client.patch<Record<string, unknown>>(
      `/admin/subscriptions/${subscriptionId}`,
      subscription,
    );
    return response;
  }

  async deleteSubscription(subscriptionId: string): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>(
      `/admin/subscriptions/${subscriptionId}`,
    );
    return response;
  }

  async getTenantSubscription(tenantId: string): Promise<Record<string, unknown>> {
    const response = await this.client.get<Record<string, unknown>>(
      `/admin/subscriptions/tenant/${tenantId}`,
    );
    return response;
  }

  // Audit Logs
  async listAuditLogs(params?: Record<string, unknown>): Promise<PaginatedResponse<AuditLog>> {
    const response = await this.client.get<PaginatedResponse<AuditLog>>("/admin/audit", {
      params,
    });
    return response;
  }

  async getAuditLog(auditId: string): Promise<AuditLog> {
    const response = await this.client.get<AuditLog>(`/admin/audit/${auditId}`);
    return response;
  }

  // GDPR Requests
  async listGdprRequests(
    params?: Record<string, unknown>,
  ): Promise<PaginatedResponse<Record<string, unknown>>> {
    const response = await this.client.get<PaginatedResponse<Record<string, unknown>>>(
      "/admin/gdpr/requests",
      { params },
    );
    return response;
  }

  async getGdprRequest(requestId: string): Promise<Record<string, unknown>> {
    const response = await this.client.get<Record<string, unknown>>(
      `/admin/gdpr/requests/${requestId}`,
    );
    return response;
  }

  // Settings
  async getPlatformSettings(): Promise<PlatformSettings> {
    const response = await this.client.get<PlatformSettings>("/admin/settings");
    return response;
  }

  // L'API n'expose que PUT sur cette route — un PATCH répond 405.
  async updatePlatformSettings(settings: PlatformSettingsUpdateRequest): Promise<PlatformSettings> {
    const response = await this.client.put<PlatformSettings>("/admin/settings", settings);
    return response;
  }

  async testEmailSettings(to: string): Promise<TestEmailResult> {
    const response = await this.client.post<TestEmailResult>("/admin/settings/test-email", {
      to,
    });
    return response;
  }

  // Roles & Permissions
  async listRoles(
    params?: Record<string, unknown>,
  ): Promise<PaginatedResponse<Record<string, unknown>>> {
    const response = await this.client.get<PaginatedResponse<Record<string, unknown>>>(
      "/admin/roles",
      {
        params,
      },
    );
    return response;
  }

  async getRole(roleId: string): Promise<Record<string, unknown>> {
    const response = await this.client.get<Record<string, unknown>>(`/admin/roles/${roleId}`);
    return response;
  }

  async listPermissions(
    params?: Record<string, unknown>,
  ): Promise<PaginatedResponse<Record<string, unknown>>> {
    const response = await this.client.get<PaginatedResponse<Record<string, unknown>>>(
      "/admin/permissions",
      { params },
    );
    return response;
  }

  async getPermission(permissionId: string): Promise<Record<string, unknown>> {
    const response = await this.client.get<Record<string, unknown>>(
      `/admin/permissions/${permissionId}`,
    );
    return response;
  }

  // Admin Invoices
  async listAdminInvoices(
    params?: Record<string, unknown>,
  ): Promise<PaginatedResponse<AdminInvoice>> {
    const response = await this.client.get<PaginatedResponse<AdminInvoice>>("/admin/invoices", {
      params,
    });
    return response;
  }

  async getAdminInvoice(invoiceId: string): Promise<AdminInvoice> {
    const response = await this.client.get<AdminInvoice>(`/admin/invoices/${invoiceId}`);
    return response;
  }

  async createAdminInvoice(invoice: Record<string, unknown>): Promise<AdminInvoice> {
    const response = await this.client.post<AdminInvoice>("/admin/invoices", invoice);
    return response;
  }

  async updateAdminInvoice(
    invoiceId: string,
    invoice: Record<string, unknown>,
  ): Promise<AdminInvoice> {
    const response = await this.client.patch<AdminInvoice>(`/admin/invoices/${invoiceId}`, invoice);
    return response;
  }

  async deleteAdminInvoice(invoiceId: string): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>(`/admin/invoices/${invoiceId}`);
    return response;
  }

  async getAdminInvoiceLines(
    invoiceId: string,
    params?: Record<string, unknown>,
  ): Promise<PaginatedResponse<AdminInvoiceLine>> {
    const response = await this.client.get<PaginatedResponse<AdminInvoiceLine>>(
      `/admin/invoices/${invoiceId}/lines`,
      { params },
    );
    return response;
  }

  async getAdminInvoiceLine(invoiceId: string, lineId: string): Promise<AdminInvoiceLine> {
    const response = await this.client.get<AdminInvoiceLine>(
      `/admin/invoices/${invoiceId}/lines/${lineId}`,
    );
    return response;
  }

  // Tenant Subscription Actions
  async updateTenantSubscriptionAction(
    tenantId: string,
    action: string,
    payload?: Record<string, unknown>,
  ): Promise<Subscription> {
    const response = await this.client.patch<Subscription>(
      `/admin/subscriptions/tenant/${tenantId}/${action}`,
      payload ?? {},
    );
    return response;
  }

  // Public Platform Settings
  async getPublicPlatformSettings(): Promise<PlatformPublicSettings> {
    const response = await this.client.get<PlatformPublicSettings>("/admin/settings/public");
    return response;
  }
}

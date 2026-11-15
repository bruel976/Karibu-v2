import { ApiClient } from "../utils/client";
import {
  Tenant,
  TenantCreateRequest,
  TenantUpdateRequest,
  TenantSettings,
  TenantDashboard,
  TenantLogo,
  TenantApiKey,
  TenantOption,
  PaginatedResponse,
} from "../types";

export class TenantService {
  constructor(private client: ApiClient) {}

  // Tenant Admin Operations (Super Admin Only)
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

  async impersonateTenant(tenantId: string): Promise<{ message: string }> {
    const response = await this.client.post<{ message: string }>(
      `/admin/tenants/${tenantId}/impersonate`,
    );
    return response;
  }

  // Tenant Settings & Dashboard
  async getTenantSettings(): Promise<TenantSettings> {
    const response = await this.client.get<TenantSettings>("/tenant/settings");
    return response;
  }

  async updateTenantSettings(settings: Record<string, unknown>): Promise<TenantSettings> {
    const response = await this.client.patch<TenantSettings>("/tenant/settings", settings);
    return response;
  }

  async getTenantDashboard(): Promise<TenantDashboard> {
    const response = await this.client.get<TenantDashboard>("/tenant/dashboard");
    return response;
  }

  // Tenant Logo
  async getTenantLogo(): Promise<TenantLogo> {
    const response = await this.client.get<TenantLogo>("/tenant/logo");
    return response;
  }

  async uploadTenantLogo(file: File): Promise<TenantLogo> {
    const response = await this.client.upload<TenantLogo>("/tenant/logo", file, "logo");
    return response;
  }

  async deleteTenantLogo(): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>("/tenant/logo");
    return response;
  }

  // Tenant API Key
  async getTenantApiKey(): Promise<TenantApiKey> {
    const response = await this.client.get<TenantApiKey>("/tenant/api-key");
    return response;
  }

  async generateTenantApiKey(): Promise<TenantApiKey> {
    const response = await this.client.post<TenantApiKey>("/tenant/api-key");
    return response;
  }

  async deleteTenantApiKey(): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>("/tenant/api-key");
    return response;
  }

  // Tenant Options
  async listTenantOptions(
    params?: Record<string, unknown>,
  ): Promise<PaginatedResponse<TenantOption>> {
    const response = await this.client.get<PaginatedResponse<TenantOption>>("/tenant/options", {
      params,
    });
    return response;
  }

  async getTenantOption(optionSlug: string): Promise<TenantOption> {
    const response = await this.client.get<TenantOption>(`/tenant/options/${optionSlug}`);
    return response;
  }

  async createTenantOption(option: Record<string, unknown>): Promise<TenantOption> {
    const response = await this.client.post<TenantOption>("/tenant/options", option);
    return response;
  }

  async updateTenantOption(
    optionSlug: string,
    option: Record<string, unknown>,
  ): Promise<TenantOption> {
    const response = await this.client.patch<TenantOption>(`/tenant/options/${optionSlug}`, option);
    return response;
  }

  async deleteTenantOption(optionSlug: string): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>(`/tenant/options/${optionSlug}`);
    return response;
  }
}

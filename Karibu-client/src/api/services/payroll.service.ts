import { ApiClient } from "../utils/client";
import {
  PayrollItem,
  PayrollItemCreateRequest,
  PayrollItemUpdateRequest,
  PayrollItemMapping,
  PayrollItemMappingRequest,
  PayrollPeriod,
  PayrollPeriodCreateRequest,
  PayrollPeriodUpdateRequest,
  PayrollProfile,
  PayrollProfileRequest,
  PayrollProfileTemplate,
  PayrollExportRequest,
  PayrollExportResult,
  PayrollLine,
  PayrollLineRequest,
  PayrollAllocationRequest,
  PayrollAllocationPreview,
  PayrollAllocationGenerateResult,
  PayrollFile,
  PayrollFileRequest,
  PaginatedResponse,
} from "../types";

export class PayrollService {
  constructor(private client: ApiClient) {}

  // Payroll Items
  async listPayrollItems(
    params?: Record<string, unknown>,
  ): Promise<PaginatedResponse<PayrollItem>> {
    const response = await this.client.get<PaginatedResponse<PayrollItem>>(
      "/tenant/payroll/items",
      { params },
    );
    return response;
  }

  async getPayrollItem(itemId: string): Promise<PayrollItem> {
    const response = await this.client.get<PayrollItem>(`/tenant/payroll/items/${itemId}`);
    return response;
  }

  async createPayrollItem(request: PayrollItemCreateRequest): Promise<PayrollItem> {
    const response = await this.client.post<PayrollItem>("/tenant/payroll/items", request);
    return response;
  }

  async updatePayrollItem(itemId: string, request: PayrollItemUpdateRequest): Promise<PayrollItem> {
    const response = await this.client.patch<PayrollItem>(
      `/tenant/payroll/items/${itemId}`,
      request,
    );
    return response;
  }

  async deletePayrollItem(itemId: string): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>(
      `/tenant/payroll/items/${itemId}`,
    );
    return response;
  }

  // Payroll Item Mappings
  async listPayrollMappings(
    params?: Record<string, unknown>,
  ): Promise<PaginatedResponse<PayrollItemMapping>> {
    const response = await this.client.get<PaginatedResponse<PayrollItemMapping>>(
      "/tenant/payroll/mappings",
      { params },
    );
    return response;
  }

  async getPayrollMapping(mappingId: string): Promise<PayrollItemMapping> {
    const response = await this.client.get<PayrollItemMapping>(
      `/tenant/payroll/mappings/${mappingId}`,
    );
    return response;
  }

  async createPayrollMapping(mapping: PayrollItemMappingRequest): Promise<PayrollItemMapping> {
    const response = await this.client.post<PayrollItemMapping>(
      "/tenant/payroll/mappings",
      mapping,
    );
    return response;
  }

  async updatePayrollMapping(
    mappingId: string,
    mapping: Partial<PayrollItemMappingRequest>,
  ): Promise<PayrollItemMapping> {
    const response = await this.client.patch<PayrollItemMapping>(
      `/tenant/payroll/mappings/${mappingId}`,
      mapping,
    );
    return response;
  }

  async deletePayrollMapping(mappingId: string): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>(
      `/tenant/payroll/mappings/${mappingId}`,
    );
    return response;
  }

  // Payroll Periods
  async listPayrollPeriods(
    params?: Record<string, unknown>,
  ): Promise<PaginatedResponse<PayrollPeriod>> {
    const response = await this.client.get<PaginatedResponse<PayrollPeriod>>(
      "/tenant/payroll/periods",
      { params },
    );
    return response;
  }

  async getPayrollPeriod(periodId: string): Promise<PayrollPeriod> {
    const response = await this.client.get<PayrollPeriod>(`/tenant/payroll/periods/${periodId}`);
    return response;
  }

  async createPayrollPeriod(request: PayrollPeriodCreateRequest): Promise<PayrollPeriod> {
    const response = await this.client.post<PayrollPeriod>("/tenant/payroll/periods", request);
    return response;
  }

  async updatePayrollPeriod(
    periodId: string,
    request: PayrollPeriodUpdateRequest,
  ): Promise<PayrollPeriod> {
    const response = await this.client.put<PayrollPeriod>(
      `/tenant/payroll/periods/${periodId}`,
      request,
    );
    return response;
  }

  async deletePayrollPeriod(periodId: string): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>(
      `/tenant/payroll/periods/${periodId}`,
    );
    return response;
  }

  // Payroll Profiles
  async listPayrollProfiles(
    params?: Record<string, unknown>,
  ): Promise<PaginatedResponse<PayrollProfile>> {
    const response = await this.client.get<PaginatedResponse<PayrollProfile>>(
      "/tenant/payroll/profiles",
      { params },
    );
    return response;
  }

  async getPayrollProfile(profileId: string): Promise<PayrollProfile> {
    const response = await this.client.get<PayrollProfile>(`/tenant/payroll/profiles/${profileId}`);
    return response;
  }

  async createPayrollProfile(profile: PayrollProfileRequest): Promise<PayrollProfile> {
    const response = await this.client.post<PayrollProfile>("/tenant/payroll/profiles", profile);
    return response;
  }

  async updatePayrollProfile(
    profileId: string,
    profile: Partial<PayrollProfileRequest>,
  ): Promise<PayrollProfile> {
    const response = await this.client.patch<PayrollProfile>(
      `/tenant/payroll/profiles/${profileId}`,
      profile,
    );
    return response;
  }

  async deletePayrollProfile(profileId: string): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>(
      `/tenant/payroll/profiles/${profileId}`,
    );
    return response;
  }

  async getPayrollProfileTemplates(): Promise<PayrollProfileTemplate[]> {
    const response = await this.client.get<PayrollProfileTemplate[]>(
      "/tenant/payroll/profiles/templates",
    );
    return response;
  }

  // Payroll Exports
  async createPayrollExport(request: PayrollExportRequest): Promise<PayrollExportResult> {
    const response = await this.client.post<PayrollExportResult>(
      "/tenant/payroll/exports",
      request,
    );
    return response;
  }

  // Payroll Allocation
  async previewPayrollAllocation(
    params?: PayrollAllocationRequest,
  ): Promise<PayrollAllocationPreview> {
    const response = await this.client.get<PayrollAllocationPreview>("/tenant/payroll/allocation", {
      params,
    });
    return response;
  }

  async generatePayrollAllocation(
    data: PayrollAllocationRequest,
  ): Promise<PayrollAllocationGenerateResult> {
    const response = await this.client.post<PayrollAllocationGenerateResult>(
      "/tenant/payroll/lines/generate",
      data,
    );
    return response;
  }

  // Payroll Lines
  async listPayrollLines(
    params?: Record<string, unknown>,
  ): Promise<PaginatedResponse<PayrollLine>> {
    const response = await this.client.get<PaginatedResponse<PayrollLine>>(
      "/tenant/payroll/lines",
      { params },
    );
    return response;
  }

  async getPayrollLine(lineId: string): Promise<PayrollLine> {
    const response = await this.client.get<PayrollLine>(`/tenant/payroll/lines/${lineId}`);
    return response;
  }

  async createPayrollLine(line: PayrollLineRequest): Promise<PayrollLine> {
    const response = await this.client.post<PayrollLine>("/tenant/payroll/lines", line);
    return response;
  }

  async updatePayrollLine(lineId: string, line: Partial<PayrollLineRequest>): Promise<PayrollLine> {
    const response = await this.client.patch<PayrollLine>(`/tenant/payroll/lines/${lineId}`, line);
    return response;
  }

  async deletePayrollLine(lineId: string): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>(
      `/tenant/payroll/lines/${lineId}`,
    );
    return response;
  }

  // Payroll Files
  async listPayrollFiles(
    params?: Record<string, unknown>,
  ): Promise<PaginatedResponse<PayrollFile>> {
    const response = await this.client.get<PaginatedResponse<PayrollFile>>(
      "/tenant/payroll-files",
      { params },
    );
    return response;
  }

  async getPayrollFile(fileId: string): Promise<PayrollFile> {
    const response = await this.client.get<PayrollFile>(`/tenant/payroll-files/${fileId}`);
    return response;
  }

  async createPayrollFile(request: PayrollFileRequest): Promise<PayrollFile> {
    const response = await this.client.post<PayrollFile>("/tenant/payroll-files", request);
    return response;
  }

  async uploadPayrollFile(
    file: File,
    additionalData?: Record<string, unknown>,
  ): Promise<PayrollFile> {
    const response = await this.client.upload<PayrollFile>(
      "/tenant/payroll-files",
      file,
      "file",
      additionalData,
    );
    return response;
  }

  async updatePayrollFile(fileId: string, data: PayrollFileRequest): Promise<PayrollFile> {
    const response = await this.client.patch<PayrollFile>(`/tenant/payroll-files/${fileId}`, data);
    return response;
  }

  async deletePayrollFile(fileId: string): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>(
      `/tenant/payroll-files/${fileId}`,
    );
    return response;
  }
}

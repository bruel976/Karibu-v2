import { ApiClient } from "../utils/client";
import { Report } from "../types";

export class ReportService {
  constructor(private client: ApiClient) {}

  async listReports(params?: Record<string, unknown>): Promise<Report[]> {
    const response = await this.client.get<Report[]>("/tenant/reports", { params });
    return response;
  }

  async getReportStatus(jobId: string): Promise<Report> {
    const response = await this.client.get<Report>(`/tenant/reports/${jobId}/status`);
    return response;
  }

  async downloadReport(jobId: string): Promise<Blob> {
    const response = await fetch(
      `${this.client["baseURL"] || ""}/tenant/reports/${jobId}/download`,
      {
        method: "GET",
        headers: {
          Authorization: `Bearer ${this.client["getToken"]?.() || ""}`,
        },
      },
    );

    if (!response.ok) {
      throw new Error(`Failed to download report: ${response.statusText}`);
    }

    return response.blob();
  }

  async generateReport(reportType: string, options?: Record<string, unknown>): Promise<Report> {
    const response = await this.client.post<Report>("/tenant/reports", {
      type: reportType,
      ...options,
    });
    return response;
  }
}

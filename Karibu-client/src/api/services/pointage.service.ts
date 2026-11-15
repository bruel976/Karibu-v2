import { ApiClient } from "../utils/client";
import {
  Pointage,
  PointageAnomaly,
  PointageCreateRequest,
  PointageUpdateRequest,
  PaginatedResponse,
} from "../types";

export class PointageService {
  constructor(private client: ApiClient) {}

  async getMyPointages(params?: Record<string, unknown>): Promise<PaginatedResponse<Pointage>> {
    const response = await this.client.get<PaginatedResponse<Pointage>>("/pointages/mine", {
      params,
    });
    return response;
  }

  async recordArrival(): Promise<Pointage> {
    const response = await this.client.post<Pointage>("/pointages/arrival");
    return response;
  }

  async recordDeparture(): Promise<Pointage> {
    const response = await this.client.post<Pointage>("/pointages/departure");
    return response;
  }

  async recordDepartureForActor(): Promise<Pointage> {
    const response = await this.client.post<Pointage>("/pointages/departure");
    return response;
  }

  async recordDepartureForPointage(pointageId: string): Promise<Pointage> {
    const response = await this.client.post<Pointage>(`/pointages/${pointageId}/departure`);
    return response;
  }

  async listPointages(params?: Record<string, unknown>): Promise<PaginatedResponse<Pointage>> {
    const response = await this.client.get<PaginatedResponse<Pointage>>("/pointages", { params });
    return response;
  }

  async getPointage(pointageId: string): Promise<Pointage> {
    const response = await this.client.get<Pointage>(`/pointages/${pointageId}`);
    return response;
  }

  async createPointage(request: PointageCreateRequest): Promise<Pointage> {
    const response = await this.client.post<Pointage>("/pointages", request);
    return response;
  }

  async updatePointage(pointageId: string, request: PointageUpdateRequest): Promise<Pointage> {
    const response = await this.client.patch<Pointage>(`/pointages/${pointageId}`, request);
    return response;
  }

  async deletePointage(pointageId: string): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>(`/pointages/${pointageId}`);
    return response;
  }

  async resolvePointageAnomaly(
    pointageId: string,
    anomalyId: string,
    request: { action: "resolved" | "dismissed"; note?: string | undefined },
  ): Promise<PointageAnomaly> {
    const response = await this.client.post<PointageAnomaly>(
      `/pointages/${pointageId}/anomalies/${anomalyId}/resolve`,
      request,
    );
    return response;
  }
}

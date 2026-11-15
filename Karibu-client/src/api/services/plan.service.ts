import { ApiClient } from "../utils/client";
import {
  Plan,
  PlanCreateRequest,
  PlanUpdateRequest,
  PlanOption,
  HealthStatus,
  PaginatedResponse,
  PublicPlan,
} from "../types";

export class PlanService {
  constructor(private client: ApiClient) {}

  async listPlans(params?: Record<string, unknown>): Promise<PaginatedResponse<Plan>> {
    const response = await this.client.get<PaginatedResponse<Plan>>("/plans", { params });
    return response;
  }

  /** Grille publique (landing page) — aucun jeton requis. */
  async getPublicPlans(): Promise<PublicPlan[]> {
    return this.client.get<PublicPlan[]>("/plans/public");
  }

  async getPlan(planId: string): Promise<Plan> {
    const response = await this.client.get<Plan>(`/plans/${planId}`);
    return response;
  }

  async createPlan(request: PlanCreateRequest): Promise<Plan> {
    const response = await this.client.post<Plan>("/plans", request);
    return response;
  }

  async updatePlan(planId: string, request: PlanUpdateRequest): Promise<Plan> {
    const response = await this.client.patch<Plan>(`/plans/${planId}`, request);
    return response;
  }

  async deletePlan(planId: string): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>(`/plans/${planId}`);
    return response;
  }

  // Plan Options
  async getPlanOptions(
    planId: string,
    params?: Record<string, unknown>,
  ): Promise<PaginatedResponse<PlanOption>> {
    const response = await this.client.get<PaginatedResponse<PlanOption>>(
      `/plans/${planId}/options`,
      { params },
    );
    return response;
  }

  async addPlanOption(planId: string, option: Record<string, unknown>): Promise<PlanOption> {
    const response = await this.client.post<PlanOption>(`/plans/${planId}/options`, option);
    return response;
  }

  async syncPlanOptions(planId: string, options: Record<string, unknown>): Promise<PlanOption[]> {
    const response = await this.client.put<PlanOption[]>(`/plans/${planId}/options`, options);
    return response;
  }

  async removePlanOption(planId: string, optionSlug: string): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>(
      `/plans/${planId}/options/${optionSlug}`,
    );
    return response;
  }

  async checkHealth(): Promise<HealthStatus> {
    const response = await this.client.get<HealthStatus>("/health");
    return response;
  }
}

import { ApiClient } from "../utils/client";
import {
  WebhookSubscription,
  WebhookCreateRequest,
  WebhookUpdateRequest,
  WebhookDelivery,
  PaginatedResponse,
} from "../types";

export class WebhookService {
  constructor(private client: ApiClient) {}

  async listWebhooks(
    params?: Record<string, unknown>,
  ): Promise<PaginatedResponse<WebhookSubscription>> {
    const response = await this.client.get<PaginatedResponse<WebhookSubscription>>(
      "/tenant/webhooks",
      { params },
    );
    return response;
  }

  async getWebhook(webhookId: string): Promise<WebhookSubscription> {
    const response = await this.client.get<WebhookSubscription>(`/tenant/webhooks/${webhookId}`);
    return response;
  }

  async createWebhook(request: WebhookCreateRequest): Promise<WebhookSubscription> {
    const response = await this.client.post<WebhookSubscription>("/tenant/webhooks", request);
    return response;
  }

  async updateWebhook(
    webhookId: string,
    request: WebhookUpdateRequest,
  ): Promise<WebhookSubscription> {
    const response = await this.client.patch<WebhookSubscription>(
      `/tenant/webhooks/${webhookId}`,
      request,
    );
    return response;
  }

  async deleteWebhook(webhookId: string): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>(`/tenant/webhooks/${webhookId}`);
    return response;
  }

  async regenerateWebhookSecret(webhookId: string): Promise<WebhookSubscription> {
    const response = await this.client.post<WebhookSubscription>(
      `/tenant/webhooks/${webhookId}/secret`,
    );
    return response;
  }

  async listWebhookDeliveries(
    webhookId: string,
    params?: Record<string, unknown>,
  ): Promise<PaginatedResponse<WebhookDelivery>> {
    const response = await this.client.get<PaginatedResponse<WebhookDelivery>>(
      `/tenant/webhooks/${webhookId}/deliveries`,
      { params },
    );
    return response;
  }

  async getWebhookDelivery(webhookId: string, deliveryId: string): Promise<WebhookDelivery> {
    const response = await this.client.get<WebhookDelivery>(
      `/tenant/webhooks/${webhookId}/deliveries/${deliveryId}`,
    );
    return response;
  }
}

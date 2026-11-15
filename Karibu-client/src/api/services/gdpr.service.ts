import { ApiClient } from "../utils/client";
import { GdprConsent } from "../types";

export class GdprService {
  constructor(private client: ApiClient) {}

  async getConsent(): Promise<GdprConsent> {
    const response = await this.client.get<GdprConsent>("/gdpr/consent");
    return response;
  }

  async updateConsent(consent: boolean): Promise<GdprConsent> {
    const response = await this.client.put<GdprConsent>("/gdpr/consent", { consent });
    return response;
  }

  async revokeConsent(): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>("/gdpr/consent");
    return response;
  }
}

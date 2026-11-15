import { ApiClient } from "../utils/client";
import { Invoice, InvoiceLine, InvoicePayRequest, PaginatedResponse } from "../types";

export class InvoiceService {
  constructor(private client: ApiClient) {}

  async listInvoices(params?: Record<string, unknown>): Promise<PaginatedResponse<Invoice>> {
    const response = await this.client.get<PaginatedResponse<Invoice>>("/invoices", { params });
    return response;
  }

  async getInvoice(invoiceId: string): Promise<Invoice> {
    const response = await this.client.get<Invoice>(`/invoices/${invoiceId}`);
    return response;
  }

  async getInvoiceLines(
    invoiceId: string,
    params?: Record<string, unknown>,
  ): Promise<PaginatedResponse<InvoiceLine>> {
    const response = await this.client.get<PaginatedResponse<InvoiceLine>>(
      `/invoices/${invoiceId}/lines`,
      { params },
    );
    return response;
  }

  async getInvoiceLine(invoiceId: string, lineId: string): Promise<InvoiceLine> {
    const response = await this.client.get<InvoiceLine>(`/invoices/${invoiceId}/lines/${lineId}`);
    return response;
  }

  async payInvoice(invoiceId: string, request: InvoicePayRequest): Promise<Invoice> {
    const response = await this.client.post<Invoice>(`/invoices/${invoiceId}/pay`, request);
    return response;
  }
}

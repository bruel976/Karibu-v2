import { ApiRequestError, composeValidationMessage } from "./errors";

interface RequestConfig {
  headers?: Record<string, string> | undefined;
  params?: Record<string, unknown> | undefined;
  timeout?: number | undefined;
}

interface ApiClientConfig {
  baseURL: string;
  timeout?: number | undefined;
  getToken?: (() => string | null) | undefined;
  onTokenExpired?: (() => void) | undefined;
}

export class ApiClient {
  private baseURL: string;
  private timeout: number;
  private getToken: (() => string | null) | undefined;
  private onTokenExpired: (() => void) | undefined;

  constructor(config: ApiClientConfig) {
    this.baseURL = config.baseURL;
    this.timeout = config.timeout || 30000;
    this.getToken = config.getToken;
    this.onTokenExpired = config.onTokenExpired;
  }

  private buildUrl(path: string, params?: Record<string, unknown>): string {
    // Concaténation explicite : new URL(path, base) écrase le préfixe du
    // baseURL (ex. /api) dès que le chemin commence par "/".
    const base = this.baseURL.endsWith("/") ? this.baseURL.slice(0, -1) : this.baseURL;
    const url = new URL(base + path);

    if (params) {
      Object.entries(params).forEach(([key, value]) => {
        if (value !== null && value !== undefined) {
          url.searchParams.append(key, String(value));
        }
      });
    }

    return url.toString();
  }

  private buildHeaders(customHeaders?: Record<string, string>): Record<string, string> {
    const headers: Record<string, string> = {
      Accept: "application/json",
      "Content-Type": "application/json",
      ...customHeaders,
    };

    const token = this.getToken?.();
    if (token) {
      headers["Authorization"] = `Bearer ${token}`;
    }

    return headers;
  }

  private async handleResponse<T>(response: Response): Promise<T> {
    const contentType = response.headers.get("content-type");
    let data: unknown;

    if (contentType?.includes("application/json")) {
      data = await response.json();
    } else {
      data = await response.text();
    }

    if (!response.ok) {
      if (response.status === 401) {
        this.onTokenExpired?.();
      }

      const errorBody = this.extractErrorBody(data);
      // Code métier du serveur (VALIDATION_FAILED, RATE_LIMITED…) quand il
      // existe ; le statut HTTP ne sert que de repli.
      const code =
        typeof errorBody?.code === "string" && errorBody.code !== ""
          ? errorBody.code
          : `HTTP_${response.status}`;
      // Pour une erreur de validation, le message serveur est toujours le
      // générique « Les données envoyées sont invalides. » : on le remplace
      // par le détail champ par champ quand il est fourni.
      const composed = composeValidationMessage(errorBody?.details);
      const errorMessage = composed ?? errorBody?.message;
      throw new ApiRequestError(
        code,
        typeof errorMessage === "string" && errorMessage !== ""
          ? errorMessage
          : response.statusText || "Une erreur est survenue. Veuillez réessayer.",
        response.status,
        errorBody?.details ?? data,
      );
    }

    // Déballage de l'enveloppe de l'API : { data } pour une ressource,
    // { data, meta } pour une liste paginée. Normalisé ici une fois pour
    // toutes les routes plutôt que service par service.
    if (typeof data === "object" && data !== null && "data" in data) {
      const envelope = data as { data: unknown; meta?: Record<string, unknown> };

      if (envelope.meta !== undefined) {
        return {
          data: envelope.data,
          pagination: { ...envelope.meta, current_page: envelope.meta["page"] },
        } as T;
      }

      return envelope.data as T;
    }

    return data as T;
  }

  private extractErrorBody(
    data: unknown,
  ): { code?: string; message?: string; details?: unknown } | null {
    if (typeof data !== "object" || data === null) {
      return null;
    }
    const error = (data as Record<string, unknown>)["error"];
    if (typeof error !== "object" || error === null) {
      return null;
    }
    return error as { code?: string; message?: string; details?: unknown };
  }

  async get<T = unknown>(path: string, config?: RequestConfig): Promise<T> {
    const url = this.buildUrl(path, config?.params);
    const headers = this.buildHeaders(config?.headers);

    const response = await fetch(url, {
      method: "GET",
      headers,
      signal: AbortSignal.timeout(config?.timeout || this.timeout),
    });

    return this.handleResponse<T>(response);
  }

  async post<T = unknown>(path: string, body?: unknown, config?: RequestConfig): Promise<T> {
    const url = this.buildUrl(path, config?.params);
    const headers = this.buildHeaders(config?.headers);

    const response = await fetch(url, {
      method: "POST",
      headers,
      ...(body ? { body: JSON.stringify(body) } : {}),
      signal: AbortSignal.timeout(config?.timeout || this.timeout),
    });

    return this.handleResponse<T>(response);
  }

  async patch<T = unknown>(path: string, body?: unknown, config?: RequestConfig): Promise<T> {
    const url = this.buildUrl(path, config?.params);
    const headers = this.buildHeaders(config?.headers);

    const response = await fetch(url, {
      method: "PATCH",
      headers,
      ...(body ? { body: JSON.stringify(body) } : {}),
      signal: AbortSignal.timeout(config?.timeout || this.timeout),
    });

    return this.handleResponse<T>(response);
  }

  async put<T = unknown>(path: string, body?: unknown, config?: RequestConfig): Promise<T> {
    const url = this.buildUrl(path, config?.params);
    const headers = this.buildHeaders(config?.headers);

    const response = await fetch(url, {
      method: "PUT",
      headers,
      ...(body ? { body: JSON.stringify(body) } : {}),
      signal: AbortSignal.timeout(config?.timeout || this.timeout),
    });

    return this.handleResponse<T>(response);
  }

  async delete<T = unknown>(path: string, config?: RequestConfig): Promise<T> {
    const url = this.buildUrl(path, config?.params);
    const headers = this.buildHeaders(config?.headers);

    const response = await fetch(url, {
      method: "DELETE",
      headers,
      signal: AbortSignal.timeout(config?.timeout || this.timeout),
    });

    return this.handleResponse<T>(response);
  }

  async upload<T = unknown>(
    path: string,
    file: File,
    fieldName: string = "file",
    additionalData?: Record<string, unknown>,
    config?: RequestConfig,
  ): Promise<T> {
    const url = this.buildUrl(path, config?.params);
    const headers = this.buildHeaders(config?.headers);

    delete headers["Content-Type"];

    const formData = new FormData();
    formData.append(fieldName, file);

    if (additionalData) {
      Object.entries(additionalData).forEach(([key, value]) => {
        if (value === null || value === undefined) return;
        if (typeof value === "string" || value instanceof Blob) {
          formData.append(key, value);
        } else {
          formData.append(key, String(value));
        }
      });
    }

    const response = await fetch(url, {
      method: "POST",
      headers,
      body: formData,
      signal: AbortSignal.timeout(config?.timeout || this.timeout),
    });

    return this.handleResponse<T>(response);
  }
}

export const createApiClient = (config: ApiClientConfig): ApiClient => {
  return new ApiClient(config);
};

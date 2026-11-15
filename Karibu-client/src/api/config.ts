import { createKaribuApi, KaribuApiManager } from "./index";

/**
 * Default API configuration
 * This file demonstrates how to configure the Karibu API client for your application
 */

let apiInstance: KaribuApiManager | null = null;

/**
 * Initialize the Karibu API client with custom configuration
 *
 * @param config - Configuration object
 * @returns The initialized API instance
 */
export function initializeKaribuApi(config: {
  baseURL: string;
  timeout?: number;
  getToken?: () => string | null;
  onTokenExpired?: () => void;
}): KaribuApiManager {
  apiInstance = createKaribuApi({
    baseURL: config.baseURL,
    timeout: config.timeout || 30000,
    getToken: config.getToken || (() => null),
    onTokenExpired: config.onTokenExpired,
  });

  return apiInstance;
}

/**
 * Get the current API instance
 *
 * @returns The API instance, or null if not initialized
 */
export function getKaribuApi(): KaribuApiManager | null {
  return apiInstance;
}

/**
 * Reset the API instance (useful for testing or logout scenarios)
 */
export function resetKaribuApi(): void {
  apiInstance = null;
}

interface ImportMetaEnv {
  [key: string]: string | boolean | undefined;
}

interface ImportMetaWithEnv {
  env?: ImportMetaEnv;
}

/**
 * Read a Vite environment variable safely (SSR-compatible).
 * Returns the fallback if `import.meta.env` is not available.
 */
function getEnv(key: string, fallback: string): string {
  try {
    const meta = import.meta as unknown as ImportMetaWithEnv;
    const value = meta.env?.[key];
    return typeof value === "string" ? value : fallback;
  } catch {
    return fallback;
  }
}

/**
 * Default timeout for API requests (ms).
 */
const DEFAULT_TIMEOUT = 30000;

/**
 * Configuration for development.
 */
export const devConfig = {
  baseURL: getEnv("VITE_API_BASE_URL", "http://127.0.0.1:8000/api"),
  timeout: Number(getEnv("VITE_API_TIMEOUT", String(DEFAULT_TIMEOUT))),
  getToken: () => {
    if (typeof window !== "undefined") {
      return localStorage.getItem("access_token");
    }
    return null;
  },
  onTokenExpired: () => {
    console.warn("Token expired");
    if (typeof window !== "undefined") {
      localStorage.removeItem("access_token");
      localStorage.removeItem("refresh_token");
      window.location.href = "/connexion";
    }
  },
};

/**
 * Configuration for production.
 */
export const prodConfig = {
  baseURL: getEnv("VITE_API_BASE_URL", "https://api.karibu.app/api"),
  timeout: Number(getEnv("VITE_API_TIMEOUT", String(DEFAULT_TIMEOUT))),
  getToken: () => {
    if (typeof window !== "undefined") {
      return localStorage.getItem("access_token");
    }
    return null;
  },
  onTokenExpired: () => {
    console.error("Session expired");
    if (typeof window !== "undefined") {
      localStorage.removeItem("access_token");
      localStorage.removeItem("refresh_token");
      window.location.href = "/connexion";
    }
  },
};

/**
 * Check if mock authentication is enabled.
 *
 * En l'absence de variable d'environnement, l'API réelle est désormais la
 * source de vérité partout : les dashboards et les données doivent refléter
 * l'état réel de la base. Le mock reste disponible en opt-in explicite
 * (VITE_ENABLE_MOCK_AUTH=true) pour les démos hors ligne. En mode réel, une
 * panne API est exposée comme une erreur explicite (status "error") — aucune
 * donnée de démo n'est servie silencieusement à la place.
 */
export function isMockAuthEnabled(): boolean {
  const value = getEnv("VITE_ENABLE_MOCK_AUTH", "");

  return value === "true" || value === "1";
}

function isDevEnvironment(): boolean {
  try {
    return import.meta.env.DEV === true;
  } catch {
    return false;
  }
}

/**
 * Get appropriate configuration based on environment.
 */
export function getConfigForEnvironment() {
  return isDevEnvironment() ? devConfig : prodConfig;
}

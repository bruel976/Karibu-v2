/**
 * API Setup for Karibu Client Application
 *
 * This file shows how to integrate the Karibu API client into your main application
 */

import { initializeKaribuApi, getConfigForEnvironment } from "./config";
import { KaribuApiManager } from "./index";
import { userMessageForError } from "./utils/errors";

/**
 * Initialize Karibu API on application startup
 */
export function setupKaribuApi(): KaribuApiManager {
  const config = getConfigForEnvironment();

  const karibuApi = initializeKaribuApi({
    baseURL: config.baseURL,
    timeout: config.timeout,
    getToken: config.getToken,
    onTokenExpired: config.onTokenExpired,
  });

  console.info("[Karibu API] Initialized", {
    baseURL: config.baseURL,
    environment: process.env["NODE_ENV"],
  });

  return karibuApi;
}

/**
 * Example integration in React main.tsx or App.tsx
 *
 * ```tsx
 * import React from 'react'
 * import ReactDOM from 'react-dom/client'
 * import App from './App'
 * import { setupKaribuApi } from '@/api/setup'
 * import { KaribuApiProvider } from '@/api/react-provider'
 * import { getConfigForEnvironment } from '@/api/config'
 *
 * // Initialize API
 * setupKaribuApi()
 *
 * const config = getConfigForEnvironment()
 *
 * ReactDOM.createRoot(document.getElementById('root')!).render(
 *   <React.StrictMode>
 *     <KaribuApiProvider
 *       baseURL={config.baseURL}
 *       timeout={config.timeout}
 *       getToken={config.getToken}
 *       onTokenExpired={config.onTokenExpired}
 *     >
 *       <App />
 *     </KaribuApiProvider>
 *   </React.StrictMode>,
 * )
 * ```
 */

/**
 * Example of checking authentication status on app load
 *
 * ```tsx
 * import { useEffect, useState } from 'react'
 * import { useKaribuApi } from '@/api/react-provider'
 *
 * export function AppLayout() {
 *   const karibuApi = useKaribuApi()
 *   const [isAuthenticated, setIsAuthenticated] = useState(false)
 *   const [isLoading, setIsLoading] = useState(true)
 *
 *   useEffect(() => {
 *     async function checkAuth() {
 *       try {
 *         const user = await karibuApi.auth.getCurrentUser()
 *         setIsAuthenticated(!!user)
 *       } catch (error) {
 *         setIsAuthenticated(false)
 *       } finally {
 *         setIsLoading(false)
 *       }
 *     }
 *
 *     checkAuth()
 *   }, [karibuApi])
 *
 *   if (isLoading) return <LoadingScreen />
 *
 *   return isAuthenticated ? <MainApp /> : <LoginPage />
 * }
 * ```
 */

/**
 * Example axios interceptor pattern (if using axios)
 *
 * ```typescript
 * import axios from 'axios'
 *
 * const client = axios.create()
 *
 * // Request interceptor to add auth token
 * client.interceptors.request.use(config => {
 *   const token = localStorage.getItem('access_token')
 *   if (token) {
 *     config.headers.Authorization = `Bearer ${token}`
 *   }
 *   return config
 * })
 *
 * // Response interceptor to handle token expiration
 * client.interceptors.response.use(
 *   response => response,
 *   async error => {
 *     if (error.response?.status === 401) {
 *       // Token expired, try to refresh
 *       const refreshToken = localStorage.getItem('refresh_token')
 *       if (refreshToken) {
 *         try {
 *           const response = await karibuApi.auth.refresh({
 *             refresh_token: refreshToken
 *           })
 *           localStorage.setItem('access_token', response.access_token)
 *           // Retry original request
 *           return client(error.config)
 *         } catch {
 *           // Refresh failed, redirect to login
 *           window.location.href = '/login'
 *         }
 *       } else {
 *         window.location.href = '/login'
 *       }
 *     }
 *     return Promise.reject(error)
 *   }
 * )
 * ```
 */

/**
 * Error handling utilities
 */

function getErrorCode(error: unknown): string | undefined {
  if (error && typeof error === "object" && "code" in error) {
    return String(error.code);
  }
  return undefined;
}

function getErrorMessage(error: unknown): string | undefined {
  if (error && typeof error === "object" && "message" in error) {
    return String(error.message);
  }
  return undefined;
}

export class ApiErrorHandler {
  static isAuthError(error: unknown): boolean {
    const code = getErrorCode(error);
    return (
      code === "AUTHENTICATION_REQUIRED" ||
      code === "FORBIDDEN" ||
      code === "HTTP_401" ||
      code === "HTTP_403"
    );
  }

  static isValidationError(error: unknown): boolean {
    const code = getErrorCode(error);
    return code === "VALIDATION_FAILED" || code === "HTTP_422";
  }

  static isNotFoundError(error: unknown): boolean {
    const code = getErrorCode(error);
    return code === "RESOURCE_NOT_FOUND" || code === "HTTP_404";
  }

  static isServerError(error: unknown): boolean {
    const code = getErrorCode(error);
    return code === "SERVER_ERROR" || (code?.startsWith("HTTP_5") ?? false);
  }

  static getUserMessage(error: unknown): string {
    if (this.isAuthError(error)) {
      return "Votre session a expiré. Reconnectez-vous.";
    }

    if (this.isValidationError(error)) {
      // Le message porté par l'erreur est déjà le détail champ par champ
      // recomposé par le client HTTP ; on ne retombe sur le générique que
      // si le serveur n'a fourni aucun détail.
      return userMessageForError(
        error,
        "Les données envoyées sont invalides. Vérifiez votre saisie.",
      );
    }

    if (this.isNotFoundError(error)) {
      return "Cette ressource est introuvable.";
    }

    if (this.isServerError(error)) {
      return "Une erreur du serveur est survenue. Réessayez plus tard.";
    }

    return getErrorMessage(error) || "Une erreur inattendue est survenue.";
  }
}

/**
 * Example usage of error handler
 *
 * ```tsx
 * import { ApiErrorHandler } from '@/api/setup'
 *
 * async function loadData() {
 *   try {
 *     const data = await karibuApi.invoices.listInvoices()
 *     setInvoices(data)
 *   } catch (error) {
 *     if (ApiErrorHandler.isAuthError(error)) {
 *       // Redirect to login
 *       window.location.href = '/login'
 *     } else {
 *       // Show error message to user
 *       const message = ApiErrorHandler.getUserMessage(error)
 *       showErrorNotification(message)
 *     }
 *   }
 * }
 * ```
 */

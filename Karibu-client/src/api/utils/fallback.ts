/**
 * Fallback Manager
 * Distinct mock-data fallback (dev/demo) from real API errors (production).
 * Logs both for debugging and notifies subscribers.
 */

export interface FallbackNotification {
  type: "info" | "warning" | "error";
  message: string;
  timestamp: Date;
  endpoint: string;
}

export class FallbackManager {
  private fallbacks: FallbackNotification[] = [];
  private errors: FallbackNotification[] = [];
  private onFallbackListeners = new Set<(notification: FallbackNotification) => void>();
  private onErrorListeners = new Set<(notification: FallbackNotification) => void>();
  private enableLogging: boolean = true;

  constructor() {
    this.fallbacks = [];
    this.errors = [];
  }

  /**
   * Subscribe to fallback (mock data) notifications.
   * Returns an unsubscribe function; multiple listeners are supported.
   */
  setOnFallback(callback: (notification: FallbackNotification) => void): () => void {
    this.onFallbackListeners.add(callback);
    return () => this.onFallbackListeners.delete(callback);
  }

  /**
   * Subscribe to API error notifications (no mock data served).
   * Returns an unsubscribe function; multiple listeners are supported.
   */
  setOnError(callback: (notification: FallbackNotification) => void): () => void {
    this.onErrorListeners.add(callback);
    return () => this.onErrorListeners.delete(callback);
  }

  /**
   * Enable/disable logging
   */
  setLogging(enabled: boolean) {
    this.enableLogging = enabled;
  }

  /**
   * Register a mock-data fallback usage (dev/demo mode only)
   */
  registerFallback(endpoint: string, error?: Error) {
    const notification: FallbackNotification = {
      type: error ? "warning" : "info",
      message: `Using mock data for ${endpoint}${error ? ": " + error.message : ""}`,
      timestamp: new Date(),
      endpoint,
    };

    this.fallbacks.push(notification);

    if (this.enableLogging) {
      console.warn(`[API Fallback] ${notification.message}`);
    }

    this.onFallbackListeners.forEach((listener) => listener(notification));

    return notification;
  }

  /**
   * Register an API failure where no mock data was served (production).
   */
  registerApiError(endpoint: string, error: Error) {
    const notification: FallbackNotification = {
      type: "error",
      message: `Échec de l'appel ${endpoint} : ${error.message}`,
      timestamp: new Date(),
      endpoint,
    };

    this.errors.push(notification);

    if (this.enableLogging) {
      console.error(`[API Error] ${notification.message}`);
    }

    this.onErrorListeners.forEach((listener) => listener(notification));

    return notification;
  }

  /**
   * Get all fallback notifications
   */
  getFallbacks(): FallbackNotification[] {
    return [...this.fallbacks];
  }

  /**
   * Get all API error notifications
   */
  getErrors(): FallbackNotification[] {
    return [...this.errors];
  }

  /**
   * Clear notification history
   */
  clearFallbacks() {
    this.fallbacks = [];
    this.errors = [];
  }

  /**
   * Check if using mock-data fallback mode
   */
  isUsingFallback(): boolean {
    return this.fallbacks.length > 0;
  }

  /**
   * Check if any API error occurred
   */
  hasErrors(): boolean {
    return this.errors.length > 0;
  }

  /**
   * Get last fallback
   */
  getLastFallback(): FallbackNotification | null {
    return this.fallbacks[this.fallbacks.length - 1] || null;
  }

  /**
   * Get last API error
   */
  getLastError(): FallbackNotification | null {
    return this.errors[this.errors.length - 1] || null;
  }
}

// Global instance
export const fallbackManager = new FallbackManager();

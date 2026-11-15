/**
 * Fallback Manager
 * Provides mock data when API is unavailable
 * Automatically logs fallback usage for debugging
 */

export interface FallbackNotification {
  type: "info" | "warning" | "error";
  message: string;
  timestamp: Date;
  endpoint: string;
}

export class FallbackManager {
  private fallbacks: FallbackNotification[] = [];
  private onFallback?: (notification: FallbackNotification) => void;
  private enableLogging: boolean = true;

  constructor() {
    this.fallbacks = [];
  }

  /**
   * Set callback for fallback notifications
   */
  setOnFallback(callback: (notification: FallbackNotification) => void) {
    this.onFallback = callback;
  }

  /**
   * Enable/disable logging
   */
  setLogging(enabled: boolean) {
    this.enableLogging = enabled;
  }

  /**
   * Register a fallback usage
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

    this.onFallback?.(notification);

    return notification;
  }

  /**
   * Get all fallback notifications
   */
  getFallbacks(): FallbackNotification[] {
    return [...this.fallbacks];
  }

  /**
   * Clear fallback history
   */
  clearFallbacks() {
    this.fallbacks = [];
  }

  /**
   * Check if using fallback mode
   */
  isUsingFallback(): boolean {
    return this.fallbacks.length > 0;
  }

  /**
   * Get last fallback
   */
  getLastFallback(): FallbackNotification | null {
    return this.fallbacks[this.fallbacks.length - 1] || null;
  }
}

// Global instance
export const fallbackManager = new FallbackManager();

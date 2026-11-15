/**
 * Tests for Safe Hooks with Fallback System
 *
 * These tests verify that:
 * 1. Safe hooks return mock data when API fails
 * 2. Safe hooks return real data when API succeeds
 * 3. isUsingFallback flag is set correctly
 * 4. Error is captured and logged
 */

import { renderHook, waitFor } from "@testing-library/react";
import {
  useSafeAsync,
  useSafeCurrentUser,
  useSafeInvoices,
  useFallbackStatus,
} from "../safe-hooks";
import { fallbackManager } from "../../utils/fallback";
import { mockData } from "../../mock";

describe("Safe Hooks - Fallback System", () => {
  beforeEach(() => {
    // Clear fallback history before each test
    fallbackManager.getFallbacks().length = 0;
  });

  describe("useSafeAsync", () => {
    it("should return mock data when API fails", async () => {
      // Create a promise that rejects
      const failingPromise = Promise.reject(new Error("API unavailable"));

      const { result } = renderHook(() => useSafeAsync(failingPromise, { user: null }));

      // Initially idle
      expect(result.current.status).toBe("idle");

      // After the hook effect runs
      await waitFor(() => {
        expect(result.current.status).toBe("success");
      });

      // Should have mock data even though API failed
      expect(result.current.data).toEqual({ user: null });
      expect(result.current.isUsingFallback).toBe(true);
      expect(result.current.error).not.toBeNull();
    });

    it("should return real data when API succeeds", async () => {
      const realData = { user: { id: "123", name: "John" } };
      const successPromise = Promise.resolve(realData);

      const { result } = renderHook(() => useSafeAsync(successPromise, { user: null }));

      await waitFor(() => {
        expect(result.current.status).toBe("success");
      });

      expect(result.current.data).toEqual(realData);
      expect(result.current.isUsingFallback).toBe(false);
      expect(result.current.error).toBeNull();
    });

    it("should trigger fallbackManager when API fails", async () => {
      const failingPromise = Promise.reject(new Error("API unavailable"));

      const spy = jest.fn();
      fallbackManager.setOnFallback(spy);

      renderHook(() => useSafeAsync(failingPromise, { data: null }));

      await waitFor(() => {
        expect(spy).toHaveBeenCalled();
      });
    });
  });

  describe("useSafeCurrentUser", () => {
    it("should return mock user when API fails", async () => {
      // Mock the API client to fail
      const { result } = renderHook(() => useSafeCurrentUser());

      await waitFor(() => {
        expect(result.current.status).not.toBe("pending");
      });

      // Should have mock user data
      expect(result.current.data).toBeDefined();
      expect(result.current.isUsingFallback).toBe(true);
    });
  });

  describe("useSafeInvoices", () => {
    it("should return mock invoices when API fails", async () => {
      const { result } = renderHook(() => useSafeInvoices({ page: 1, perPage: 10 }));

      await waitFor(() => {
        expect(result.current.status).not.toBe("pending");
      });

      // Should have mock invoice data
      expect(result.current.data?.data).toBeDefined();
      expect(result.current.data?.data.length).toBeGreaterThan(0);
      expect(result.current.isUsingFallback).toBe(true);
    });

    it("should have proper pagination info", async () => {
      const { result } = renderHook(() => useSafeInvoices({ page: 1, perPage: 5 }));

      await waitFor(() => {
        expect(result.current.data?.pagination).toBeDefined();
      });

      const pagination = result.current.data?.pagination;
      expect(pagination?.current_page).toBeDefined();
      expect(pagination?.per_page).toBeDefined();
      expect(pagination?.total).toBeDefined();
      expect(pagination?.last_page).toBeDefined();
    });

    it("should handle different page numbers", async () => {
      const { result } = renderHook(() => useSafeInvoices({ page: 2, perPage: 5 }));

      await waitFor(() => {
        expect(result.current.data).toBeDefined();
      });

      const pagination = result.current.data?.pagination;
      expect(pagination?.current_page).toBe(2);
    });
  });

  describe("useFallbackStatus", () => {
    it("should provide fallback status", async () => {
      const { result } = renderHook(() => useFallbackStatus());

      expect(result.current.isUsingFallback).toBeDefined();
      expect(result.current.message).toBeDefined();
      expect(typeof result.current.clearMessage).toBe("function");
    });

    it("should allow clearing the message", () => {
      const { result } = renderHook(() => useFallbackStatus());

      expect(typeof result.current.clearMessage).toBe("function");
      result.current.clearMessage();

      // After clearing, message should be empty
      expect(result.current.message).toBe("");
    });
  });

  describe("Fallback Manager", () => {
    it("should track fallback events", () => {
      const notification = {
        endpoint: "GET /api/invoices",
        error: new Error("API down"),
        timestamp: Date.now(),
      };

      fallbackManager.registerFallback(notification);

      const fallbacks = fallbackManager.getFallbacks();
      expect(fallbacks.length).toBeGreaterThan(0);
    });

    it("should check if in fallback mode", () => {
      const notification = {
        endpoint: "GET /api/invoices",
        error: new Error("API down"),
        timestamp: Date.now(),
      };

      fallbackManager.registerFallback(notification);

      expect(fallbackManager.isUsingFallback()).toBe(true);
    });

    it("should call onFallback callback", () => {
      const callback = jest.fn();
      fallbackManager.setOnFallback(callback);

      const notification = {
        endpoint: "GET /api/invoices",
        error: new Error("API down"),
        timestamp: Date.now(),
      };

      fallbackManager.registerFallback(notification);

      expect(callback).toHaveBeenCalledWith(
        expect.objectContaining({
          endpoint: "GET /api/invoices",
        }),
      );
    });

    it("should handle logging", () => {
      const consoleSpy = jest.spyOn(console, "warn");

      fallbackManager.setLogging(true);

      const notification = {
        endpoint: "GET /api/invoices",
        error: new Error("API down"),
        timestamp: Date.now(),
      };

      fallbackManager.registerFallback(notification);

      expect(consoleSpy).toHaveBeenCalled();

      consoleSpy.mockRestore();
    });
  });

  describe("Mock Data Quality", () => {
    it("should have realistic mock invoices", () => {
      expect(mockData.invoices.data.length).toBeGreaterThan(0);

      const invoice = mockData.invoices.data[0];
      expect(invoice.id).toBeDefined();
      expect(invoice.number).toBeDefined();
      expect(invoice.client_name).toBeDefined();
      expect(invoice.total_amount).toBeGreaterThan(0);
      expect(invoice.status).toMatch(/draft|pending|paid|cancelled/);
    });

    it("should have realistic mock users", () => {
      expect(mockData.users.length).toBeGreaterThan(0);

      const user = mockData.users[0];
      expect(user.id).toBeDefined();
      expect(user.first_name).toBeDefined();
      expect(user.last_name).toBeDefined();
      expect(user.email).toBeDefined();
      expect(user.email).toMatch(/@/);
    });

    it("should have realistic mock plans", () => {
      expect(mockData.plans.data.length).toBeGreaterThan(0);

      const plan = mockData.plans.data[0];
      expect(plan.id).toBeDefined();
      expect(plan.name).toBeDefined();
      expect(plan.price).toBeGreaterThan(0);
    });
  });

  describe("Error Handling", () => {
    it("should catch and store errors", async () => {
      const error = new Error("Network timeout");
      const failingPromise = Promise.reject(error);

      const { result } = renderHook(() => useSafeAsync(failingPromise, null));

      await waitFor(() => {
        expect(result.current.error).toBeDefined();
      });

      expect(result.current.error?.message).toContain("timeout");
    });

    it("should not throw when API fails", async () => {
      expect(() => {
        renderHook(() => useSafeInvoices());
      }).not.toThrow();
    });

    it("should recover from errors", async () => {
      let callCount = 0;
      const intermittentAPI = () => {
        callCount++;
        if (callCount === 1) {
          return Promise.reject(new Error("First call fails"));
        }
        return Promise.resolve({ data: "success" });
      };

      const { result, rerender } = renderHook(() => useSafeAsync(intermittentAPI(), null));

      await waitFor(() => {
        expect(result.current.status).toBe("success");
      });

      // First call should have used fallback
      expect(result.current.isUsingFallback).toBe(true);

      // Second call should get real data
      rerender();
      await waitFor(() => {
        expect(result.current.data).toEqual({ data: "success" });
      });
    });
  });
});

/**
 * Manual Testing Checklist
 *
 * Run these tests:
 * npm test -- safe-hooks.test.tsx
 *
 * Expected results:
 * ✅ All tests pass
 * ✅ Mock data is returned on API failure
 * ✅ Real data is returned on API success
 * ✅ isUsingFallback flag is set correctly
 * ✅ Errors are captured and logged
 * ✅ Fallback manager tracks events
 * ✅ Callbacks are triggered
 * ✅ Mock data matches API types
 */

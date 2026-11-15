/**
 * Tests for Safe Hooks with Fallback System
 *
 * These tests verify that:
 * 1. Safe hooks return an explicit error when API fails in real mode
 * 2. Safe hooks return real data when API succeeds
 * 3. isUsingFallback flag is only set in mock-demo mode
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
    it("should return an explicit error when API fails (real mode)", async () => {
      // Create a promise that rejects
      const failingPromise = Promise.reject(new Error("API unavailable"));

      const { result } = renderHook(() => useSafeAsync(failingPromise, { user: null }));

      // Initially idle
      expect(result.current.status).toBe("idle");

      // After the hook effect runs
      await waitFor(() => {
        expect(result.current.status).toBe("error");
      });

      // No mock data is served in real mode : the failure is exposed.
      expect(result.current.data).toBeNull();
      expect(result.current.isUsingFallback).toBe(false);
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

    it("should trigger fallbackManager error tracking when API fails", async () => {
      const failingPromise = Promise.reject(new Error("API unavailable"));

      const spy = jest.fn();
      fallbackManager.setOnError(spy);

      renderHook(() => useSafeAsync(failingPromise, { data: null }));

      await waitFor(() => {
        expect(spy).toHaveBeenCalled();
      });
    });
  });

  describe("useSafeCurrentUser", () => {
    it("should return an error when API fails (real mode)", async () => {
      const { result } = renderHook(() => useSafeCurrentUser());

      await waitFor(() => {
        expect(result.current.status).not.toBe("pending");
      });

      // Real mode : no mock user is served on failure.
      expect(result.current.data).toBeNull();
      expect(result.current.status).toBe("error");
      expect(result.current.isUsingFallback).toBe(false);
    });
  });

  describe("useSafeInvoices", () => {
    it("should return an error when API fails (real mode)", async () => {
      const { result } = renderHook(() => useSafeInvoices({ page: 1, perPage: 10 }));

      await waitFor(() => {
        expect(result.current.status).not.toBe("pending");
      });

      // Real mode : no mock invoice data is served on failure.
      expect(result.current.data).toBeNull();
      expect(result.current.status).toBe("error");
      expect(result.current.isUsingFallback).toBe(false);
    });

    it("should have proper pagination info when API succeeds", async () => {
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

    it("should handle different page numbers when API succeeds", async () => {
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
      fallbackManager.registerFallback("GET /api/invoices", new Error("API down"));

      const fallbacks = fallbackManager.getFallbacks();
      expect(fallbacks.length).toBeGreaterThan(0);
    });

    it("should track API errors separately from fallbacks", () => {
      fallbackManager.registerApiError("GET /api/invoices", new Error("API down"));

      const errors = fallbackManager.getErrors();
      expect(errors.length).toBeGreaterThan(0);
      expect(errors[errors.length - 1].type).toBe("error");
    });

    it("should check if in fallback mode", () => {
      fallbackManager.registerFallback("GET /api/invoices", new Error("API down"));

      expect(fallbackManager.isUsingFallback()).toBe(true);
    });

    it("should call onFallback callback", () => {
      const callback = jest.fn();
      fallbackManager.setOnFallback(callback);

      fallbackManager.registerFallback("GET /api/invoices", new Error("API down"));

      expect(callback).toHaveBeenCalledWith(
        expect.objectContaining({
          endpoint: "GET /api/invoices",
        }),
      );
    });

    it("should handle logging", () => {
      const consoleSpy = jest.spyOn(console, "warn");

      fallbackManager.setLogging(true);

      fallbackManager.registerFallback("GET /api/invoices", new Error("API down"));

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
        expect(result.current.status).toBe("error");
      });

      // First call is an explicit error, no mock data served
      expect(result.current.isUsingFallback).toBe(false);
      expect(result.current.data).toBeNull();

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

/**
 * Fallback Status Banner Component
 * Displays when using mock data
 */

import React from "react";
import { X } from "lucide-react";
import { useFallbackStatus } from "@/api/hooks/safe-hooks";

export function FallbackBanner() {
  const { message, clearMessage } = useFallbackStatus();

  if (!message) return null;

  return (
    <div
      style={{
        position: "fixed",
        top: 0,
        left: 0,
        right: 0,
        backgroundColor: "#fef3c7",
        borderBottom: "2px solid #f59e0b",
        padding: "12px 20px",
        display: "flex",
        justifyContent: "space-between",
        alignItems: "center",
        zIndex: 9999,
        boxShadow: "0 2px 4px rgba(0,0,0,0.1)",
        fontSize: "14px",
        fontWeight: "500",
        color: "#92400e",
      }}
    >
      <span>{message}</span>
      <button
        aria-label="Fermer"
        onClick={clearMessage}
        style={{
          background: "transparent",
          border: "none",
          cursor: "pointer",
          color: "#92400e",
          padding: "0 8px",
          display: "flex",
          alignItems: "center",
        }}
      >
        <X className="size-[18px]" />
      </button>
    </div>
  );
}

/**
 * Fallback Status Badge (small indicator)
 */
export function FallbackBadge() {
  const { isUsingFallback } = useFallbackStatus();

  if (!isUsingFallback) return null;

  return (
    <div
      style={{
        display: "inline-flex",
        alignItems: "center",
        gap: "6px",
        backgroundColor: "#fef3c7",
        border: "1px solid #f59e0b",
        borderRadius: "4px",
        padding: "4px 8px",
        fontSize: "12px",
        fontWeight: "600",
        color: "#92400e",
      }}
    >
      <span
        style={{
          width: "8px",
          height: "8px",
          borderRadius: "9999px",
          backgroundColor: "#f59e0b",
          flexShrink: 0,
        }}
      />
      <span>Demo Mode</span>
    </div>
  );
}

/**
 * Usage in your app:
 *
 * Add to your main layout:
 * <FallbackBanner />
 *
 * Or use the badge:
 * <FallbackBadge />
 */

import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useState,
  type ReactNode,
} from "react";

import { THEME_STORAGE_KEY as STORAGE_KEY } from "./theme-script";

/**
 * Dual-theme management for the Karibu Dagoni design system.
 *
 * The active theme is the `data-theme` attribute on <html> ("dark" | "light").
 * An inline script in the root shell resolves and applies it before first
 * paint (no flash); this provider keeps React in sync, persists the user's
 * explicit choice and follows the OS preference while no choice exists.
 */

export type ThemeMode = "dark" | "light" | "system";
export type ResolvedTheme = "dark" | "light";

function readStoredMode(): ThemeMode {
  if (typeof window === "undefined") return "system";
  try {
    const stored = window.localStorage.getItem(STORAGE_KEY);
    return stored === "dark" || stored === "light" ? stored : "system";
  } catch {
    return "system";
  }
}

function systemTheme(): ResolvedTheme {
  return window.matchMedia("(prefers-color-scheme: light)").matches ? "light" : "dark";
}

function applyTheme(theme: ResolvedTheme) {
  document.documentElement.dataset["theme"] = theme;
}

type ThemeContextValue = {
  /** What the user picked (or "system" when following the OS preference). */
  mode: ThemeMode;
  /** Theme actually rendered — never "system". */
  resolved: ResolvedTheme;
  setMode: (mode: ThemeMode) => void;
  /** Switch to the opposite of the currently rendered theme. */
  toggle: () => void;
};

const ThemeContext = createContext<ThemeContextValue | null>(null);

export function ThemeProvider({ children }: { children: ReactNode }) {
  const [mode, setModeState] = useState<ThemeMode>(readStoredMode);
  const [resolved, setResolved] = useState<ResolvedTheme>(() => {
    if (typeof document === "undefined") return "dark";
    return document.documentElement.dataset["theme"] === "light" ? "light" : "dark";
  });

  // Resolve + apply whenever the mode changes, and persist explicit choices.
  useEffect(() => {
    const next = mode === "system" ? systemTheme() : mode;
    setResolved(next);
    applyTheme(next);
    try {
      if (mode === "system") {
        window.localStorage.removeItem(STORAGE_KEY);
      } else {
        window.localStorage.setItem(STORAGE_KEY, mode);
      }
    } catch {
      // Storage unavailable (private mode…): the theme still applies for the session.
    }
  }, [mode]);

  // While following the OS preference, react to system theme changes live.
  useEffect(() => {
    if (mode !== "system") return;
    const media = window.matchMedia("(prefers-color-scheme: light)");
    const onChange = () => {
      const next = media.matches ? "light" : "dark";
      setResolved(next);
      applyTheme(next);
    };
    media.addEventListener("change", onChange);
    return () => media.removeEventListener("change", onChange);
  }, [mode]);

  const setMode = useCallback((next: ThemeMode) => setModeState(next), []);

  const toggle = useCallback(() => {
    setModeState(resolved === "dark" ? "light" : "dark");
  }, [resolved]);

  const value = useMemo(
    () => ({ mode, resolved, setMode, toggle }),
    [mode, resolved, setMode, toggle],
  );

  return <ThemeContext.Provider value={value}>{children}</ThemeContext.Provider>;
}

export function useTheme(): ThemeContextValue {
  const context = useContext(ThemeContext);
  if (!context) {
    throw new Error("useTheme must be used within a ThemeProvider");
  }
  return context;
}

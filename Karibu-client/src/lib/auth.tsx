import { createContext, useContext, useEffect, useMemo, useState, type ReactNode } from "react";
import { useKaribuApi } from "@/api/react-provider";
import { isMockAuthEnabled } from "@/api/config";
import type { User } from "@/api/types";

export type UserRole = "super_admin" | "tenant_admin" | "employee";

export type AuthUser = {
  id: string;
  name: string;
  email: string;
  role: UserRole;
  company?: string | undefined;
};

type AuthContextValue = {
  user: AuthUser | null;
  isLoading: boolean;
  login: (email: string, password: string) => Promise<boolean>;
  logout: () => Promise<void>;
  requestOtp: (identifiant: string) => Promise<void>;
  verifyOtp: (identifiant: string, code: string) => Promise<AuthUser | null>;
  definePassword: (password: string) => Promise<boolean>;
};

const MOCK_USERS: Array<AuthUser & { password: string }> = [
  {
    id: "mock-super-admin",
    name: "Super Administrateur",
    email: "superadmin@karibu-dagoni.test",
    password: "SuperAdmin123!",
    role: "super_admin",
  },
  {
    id: "mock-tenant-admin",
    name: "Moussa Ahamada",
    email: "tenantadmin@karibu-dagoni.test",
    password: "TenantAdmin123!",
    role: "tenant_admin",
    company: "Clinique de Mamoudzou",
  },
];

const STORAGE_KEY = "karibu-auth-user";
const TOKEN_KEY = "access_token";
const REFRESH_TOKEN_KEY = "refresh_token";

const AuthContext = createContext<AuthContextValue | null>(null);

function mapApiUser(apiUser: User): AuthUser {
  return {
    id: apiUser.id,
    name: apiUser.name ?? apiUser.email.split("@")[0] ?? apiUser.email,
    email: apiUser.email,
    role: (apiUser.role as UserRole) ?? "employee",
    company: apiUser.company ?? apiUser.tenant?.name,
  };
}

export function AuthProvider({ children }: { children: ReactNode }) {
  const karibuApi = useKaribuApi();
  const [user, setUser] = useState<AuthUser | null>(null);
  const [isLoading, setIsLoading] = useState(true);

  useEffect(() => {
    let cancelled = false;

    async function restoreSession() {
      if (typeof window === "undefined") {
        setIsLoading(false);
        return;
      }

      const storedUser = window.localStorage.getItem(STORAGE_KEY);
      const token = window.localStorage.getItem(TOKEN_KEY);

      if (storedUser) {
        try {
          const parsed = JSON.parse(storedUser) as AuthUser;
          if (!cancelled) setUser(parsed);
        } catch {
          window.localStorage.removeItem(STORAGE_KEY);
        }
      }

      if (token && !isMockAuthEnabled()) {
        try {
          const me = await karibuApi.auth.getCurrentUser();
          const mapped = mapApiUser(me.user);
          if (!cancelled) {
            setUser(mapped);
            window.localStorage.setItem(STORAGE_KEY, JSON.stringify(mapped));
          }
        } catch {
          window.localStorage.removeItem(TOKEN_KEY);
          window.localStorage.removeItem(REFRESH_TOKEN_KEY);
          window.localStorage.removeItem(STORAGE_KEY);
          if (!cancelled) setUser(null);
        }
      }

      if (!cancelled) setIsLoading(false);
    }

    void restoreSession();

    return () => {
      cancelled = true;
    };
  }, [karibuApi]);

  const value = useMemo<AuthContextValue>(
    () => ({
      user,
      isLoading,
      login: async (email, password) => {
        if (isMockAuthEnabled()) {
          const match = MOCK_USERS.find(
            (candidate) => candidate.email === email && candidate.password === password,
          );
          if (!match) return false;
          const authenticatedUser: AuthUser = {
            id: match.id,
            name: match.name,
            email: match.email,
            role: match.role,
            company: match.company,
          };
          setUser(authenticatedUser);
          window.localStorage.setItem(STORAGE_KEY, JSON.stringify(authenticatedUser));
          return true;
        }

        try {
          const response = await karibuApi.auth.login({ email, password });
          const authenticatedUser = mapApiUser(response.user);

          if (typeof window !== "undefined") {
            window.localStorage.setItem(TOKEN_KEY, response.tokens.access_token);
            window.localStorage.setItem(REFRESH_TOKEN_KEY, response.tokens.refresh_token);
            window.localStorage.setItem(STORAGE_KEY, JSON.stringify(authenticatedUser));
          }

          setUser(authenticatedUser);
          return true;
        } catch {
          return false;
        }
      },
      logout: async () => {
        if (!isMockAuthEnabled()) {
          try {
            await karibuApi.auth.logout();
          } catch {
            // Ignore logout errors on the client side.
          }
        }

        if (typeof window !== "undefined") {
          window.localStorage.removeItem(TOKEN_KEY);
          window.localStorage.removeItem(REFRESH_TOKEN_KEY);
          window.localStorage.removeItem(STORAGE_KEY);
        }

        setUser(null);
      },
      requestOtp: async (identifiant) => {
        if (isMockAuthEnabled()) {
          // Même sémantique anti-énumération qu'en mode réel : succès silencieux.
          return;
        }
        await karibuApi.auth.requestOtp({ identifiant });
      },
      verifyOtp: async (identifiant, code) => {
        if (isMockAuthEnabled()) {
          const match = MOCK_USERS.find((candidate) => candidate.email === identifiant);
          if (!match || !/^[0-9]{6}$/.test(code)) return null;
          const authenticatedUser: AuthUser = {
            id: match.id,
            name: match.name,
            email: match.email,
            role: match.role,
            company: match.company,
          };
          setUser(authenticatedUser);
          window.localStorage.setItem(STORAGE_KEY, JSON.stringify(authenticatedUser));
          return authenticatedUser;
        }

        try {
          const response = await karibuApi.auth.verifyOtp({ identifiant, code });
          const authenticatedUser = mapApiUser(response.user);

          if (typeof window !== "undefined") {
            window.localStorage.setItem(TOKEN_KEY, response.tokens.access_token);
            window.localStorage.setItem(REFRESH_TOKEN_KEY, response.tokens.refresh_token);
            window.localStorage.setItem(STORAGE_KEY, JSON.stringify(authenticatedUser));
          }

          setUser(authenticatedUser);
          return authenticatedUser;
        } catch {
          return null;
        }
      },
      definePassword: async (password) => {
        if (isMockAuthEnabled()) {
          return true;
        }

        try {
          const response = await karibuApi.auth.changePassword({
            nouveau_mot_de_passe: password,
          });
          // Le changement révoque toutes les sessions : stocker les nouveaux jetons.
          if (typeof window !== "undefined" && response.tokens) {
            window.localStorage.setItem(TOKEN_KEY, response.tokens.access_token);
            window.localStorage.setItem(REFRESH_TOKEN_KEY, response.tokens.refresh_token);
          }
          return true;
        } catch {
          return false;
        }
      },
    }),
    [isLoading, user, karibuApi],
  );

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export function useAuth() {
  const context = useContext(AuthContext);
  if (!context) throw new Error("useAuth doit être utilisé dans AuthProvider.");
  return context;
}

export const MOCK_LOGIN_HINTS = [
  { role: "Super admin", email: "superadmin@karibu-dagoni.test", password: "SuperAdmin123!" },
  { role: "Tenant admin", email: "tenantadmin@karibu-dagoni.test", password: "TenantAdmin123!" },
] as const;
